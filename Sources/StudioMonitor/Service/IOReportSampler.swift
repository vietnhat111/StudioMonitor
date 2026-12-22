import Darwin
import Foundation
import IOKit
import StudioCore

/// Đọc tần số cụm CPU / GPU và điện năng CPU / GPU / ANE / RAM qua IOReport
/// (thư viện riêng /usr/lib/libIOReport.dylib, giống macmon, không cần root).
/// Nạp động bằng dlopen: thiếu hàm nào thì tắt hẳn, không làm app lỗi.
/// Chỉ dùng trên hàng đợi lấy mẫu.
final class IOReportSampler {
    private typealias CopyChannels = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
    private typealias MergeChannels = @convention(c) (CFMutableDictionary, CFMutableDictionary, CFTypeRef?) -> Void
    private typealias CreateSubscription = @convention(c) (UnsafeMutableRawPointer?, CFMutableDictionary,
        UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> OpaquePointer?
    private typealias CreateSamples = @convention(c) (OpaquePointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias CreateDelta = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias GetString = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias GetInteger = @convention(c) (CFDictionary, Int32) -> Int64
    private typealias GetCount = @convention(c) (CFDictionary) -> Int32
    private typealias GetStateName = @convention(c) (CFDictionary, Int32) -> Unmanaged<CFString>?
    private typealias GetResidency = @convention(c) (CFDictionary, Int32) -> Int64

    private struct API {
        let copyChannels: CopyChannels
        let merge: MergeChannels
        let subscribe: CreateSubscription
        let samples: CreateSamples
        let delta: CreateDelta
        let group: GetString
        let subGroup: GetString
        let channelName: GetString
        let unit: GetString
        let integer: GetInteger
        let stateCount: GetCount
        let stateName: GetStateName
        let residency: GetResidency
    }

    private enum Group {
        static let energy = "Energy Model"
        static let cpu = "CPU Stats"
        static let cpuClusters = "CPU Complex Performance States"
        static let gpu = "GPU Stats"
        static let gpuStates = "GPU Performance States"
        static let gpuChannel = "GPUPH"
    }

    /// Khoá bảng tần số quen thuộc trong "pmgr" (M1–M4); chip mới hơn chọn theo số mức khớp.
    private enum TableKey {
        static let efficiency = ["voltage-states1-sram"]
        static let performance = ["voltage-states5-sram"]
        static let gpu = ["voltage-states9", "voltage-states9-sram"]
    }

    private var api: API?
    private var failed = false
    private var subscription: OpaquePointer?
    private var subscribed: CFMutableDictionary?
    private var previous: (sample: CFDictionary, time: TimeInterval)?
    private var tables: [String: [Double]] = [:]
    private let highTitle: String
    private let lowTitle: String

    init() {
        highTitle = CoreClusterName.title(SystemAPI.sysctlString("hw.perflevel0.name") ?? "Performance")
        lowTitle = CoreClusterName.title(SystemAPI.sysctlString("hw.perflevel1.name") ?? "Efficiency")
    }

    /// Bỏ trạng thái cũ (khi tắt tuỳ chọn) để lần bật lại không tính delta quá dài.
    func reset() { previous = nil }

    func sample(time: TimeInterval) -> ChipMetrics? {
        guard prepare(), let api, let subscription, let subscribed,
              let current = api.samples(subscription, subscribed, nil)?.takeRetainedValue() else { return nil }
        defer { previous = (current, time) }
        guard let prev = previous, time > prev.time,
              let delta = api.delta(prev.sample, current, nil)?.takeRetainedValue(),
              let channels = (delta as NSDictionary)["IOReportChannels"] as? [NSDictionary] else { return nil }
        let metrics = parse(channels.map { $0 as CFDictionary }, seconds: time - prev.time, api: api)
        return metrics.isEmpty ? nil : metrics
    }

    // MARK: - Đọc kênh

    private func parse(_ channels: [CFDictionary], seconds: Double, api: API) -> ChipMetrics {
        var energy: [EnergyChannel: Double] = [:]
        var clusters: [(name: String, mhz: Double, max: Double)] = []
        var metrics = ChipMetrics()

        for ch in channels {
            let group = api.group(ch)?.takeUnretainedValue() as String? ?? ""
            let sub = api.subGroup(ch)?.takeUnretainedValue() as String? ?? ""
            let name = api.channelName(ch)?.takeUnretainedValue() as String? ?? ""
            switch group {
            case Group.energy:
                guard let kind = EnergyChannel.classify(name),
                      let unit = api.unit(ch)?.takeUnretainedValue() as String?,
                      let joules = EnergyUnit.joules(api.integer(ch, 0), unit: unit) else { continue }
                energy[kind, default: 0] += joules
            case Group.cpu where sub == Group.cpuClusters:
                let preferred = name.hasPrefix("E") ? TableKey.efficiency : TableKey.performance
                if let f = frequency(ch, preferred: preferred, api: api) { clusters.append((name, f.mhz, f.max)) }
            case Group.gpu where sub == Group.gpuStates && name == Group.gpuChannel:
                if let f = frequency(ch, preferred: TableKey.gpu, api: api) {
                    metrics.gpuMHz = f.mhz
                    metrics.gpuMaxMHz = f.max
                }
            default:
                continue
            }
        }

        metrics.cpuPower = energy[.cpu].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.gpuPower = energy[.gpu].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.anePower = energy[.ane].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.dramPower = energy[.dram].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.clusters = Self.group(clusters, high: highTitle, low: lowTitle)
        return metrics
    }

    /// Cụm có tần số tối đa cao nhất là cụm "cao" (perflevel0), còn lại là cụm "thấp"; gộp cụm cùng loại.
    private static func group(_ raw: [(name: String, mhz: Double, max: Double)], high: String, low: String)
        -> [ClusterFrequency] {
        guard let top = raw.map(\.max).max() else { return [] }
        let hi = raw.filter { $0.max >= top * 0.98 }
        let lo = raw.filter { $0.max < top * 0.98 }
        func merge(_ items: [(name: String, mhz: Double, max: Double)], _ title: String) -> ClusterFrequency? {
            guard !items.isEmpty else { return nil }
            return ClusterFrequency(name: title, mhz: items.map(\.mhz).max() ?? 0, maxMHz: items.map(\.max).max() ?? 0)
        }
        return [merge(hi, high), merge(lo, low)].compactMap { $0 }
    }

    private func frequency(_ ch: CFDictionary, preferred: [String], api: API) -> (mhz: Double, max: Double)? {
        let count = api.stateCount(ch)
        guard count > 0 else { return nil }
        var residencies: [Int64] = []
        for i in 0..<count {
            let state = api.stateName(ch, i)?.takeUnretainedValue() as String? ?? ""
            if FrequencyTable.isIdle(state) { continue }
            residencies.append(api.residency(ch, i))
        }
        guard let table = FrequencyTable.pick(stateCount: residencies.count, preferred: preferred, tables: tables),
              let mhz = FrequencyTable.average(residencies: residencies, table: table) else { return nil }
        return (mhz, table.max() ?? 0)
    }

    // MARK: - Khởi tạo

    private func prepare() -> Bool {
        if subscription != nil { return true }
        if failed { return false }
        guard let api = Self.load() else { failed = true; return false }
        self.api = api
        guard let energy = api.copyChannels(Group.energy as CFString, nil, 0, 0, 0)?.takeRetainedValue() else {
            failed = true
            return false
        }
        if let cpu = api.copyChannels(Group.cpu as CFString, nil, 0, 0, 0)?.takeRetainedValue() {
            api.merge(energy, cpu, nil)
        }
        if let gpu = api.copyChannels(Group.gpu as CFString, nil, 0, 0, 0)?.takeRetainedValue() {
            api.merge(energy, gpu, nil)
        }
        var subbed: Unmanaged<CFMutableDictionary>?
        guard let sub = api.subscribe(nil, energy, &subbed, 0, nil), let subbed else {
            failed = true
            return false
        }
        subscription = sub
        subscribed = subbed.takeRetainedValue()
        tables = Self.readTables()
        return true
    }

    private static func load() -> API? {
        guard let handle = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW) else { return nil }
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let p = dlsym(handle, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        guard let copy = sym("IOReportCopyChannelsInGroup", CopyChannels.self),
              let merge = sym("IOReportMergeChannels", MergeChannels.self),
              let subscribe = sym("IOReportCreateSubscription", CreateSubscription.self),
              let samples = sym("IOReportCreateSamples", CreateSamples.self),
              let delta = sym("IOReportCreateSamplesDelta", CreateDelta.self),
              let group = sym("IOReportChannelGetGroup", GetString.self),
              let subGroup = sym("IOReportChannelGetSubGroup", GetString.self),
              let name = sym("IOReportChannelGetChannelName", GetString.self),
              let unit = sym("IOReportChannelGetUnitLabel", GetString.self),
              let integer = sym("IOReportSimpleGetIntegerValue", GetInteger.self),
              let count = sym("IOReportStateGetCount", GetCount.self),
              let stateName = sym("IOReportStateGetNameForIndex", GetStateName.self),
              let residency = sym("IOReportStateGetResidency", GetResidency.self) else { return nil }
        return API(copyChannels: copy, merge: merge, subscribe: subscribe, samples: samples, delta: delta,
                   group: group, subGroup: subGroup, channelName: name, unit: unit, integer: integer,
                   stateCount: count, stateName: stateName, residency: residency)
    }

    /// Bảng tần số trong thiết bị "pmgr" của IORegistry: mọi thuộc tính "voltage-states*".
    private static func readTables() -> [String: [Double]] {
        var result: [String: [Double]] = [:]
        SystemAPI.forEachService(matching: "AppleARMIODevice") { service in
            var nameBuf = [CChar](repeating: 0, count: 128)
            guard IORegistryEntryGetName(service, &nameBuf) == KERN_SUCCESS,
                  String(cString: nameBuf) == "pmgr" else { return }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any] else { return }
            for (key, value) in dict where key.hasPrefix("voltage-states") {
                guard let data = value as? Data else { continue }
                let table = FrequencyTable.parse([UInt8](data))
                if !table.isEmpty { result[key] = table }
            }
        }
        return result
    }
}
