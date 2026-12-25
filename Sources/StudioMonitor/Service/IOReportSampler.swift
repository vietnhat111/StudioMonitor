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
        static let cpuCores = "CPU Core Performance States"
        static let gpu = "GPU Stats"
        static let gpuStates = "GPU Performance States"
        static let gpuChannel = "GPUPH"
        /// M5 đổi tên nhóm "PMP" thành "PMP0" (và "PMP1" trên Ultra).
        static let pmp = ["PMP", "PMP0", "PMP1"]
        static let bandwidth = "DCS BW"
        static let pmpEnergy = "Energy"
    }

    private static let gpuTable = "voltage-states9"

    private var api: API?
    private var failed = false
    private var subscription: OpaquePointer?
    private var subscribed: CFMutableDictionary?
    private var previous: (sample: CFDictionary, time: TimeInterval)?
    private var tables: [String: [Double]] = [:]
    private var accClusters: [UInt8]?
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
        var high = TierSum(), low = TierSum()
        var histogram: [Double] = []
        var lanes: [(name: String, gbps: Double)] = []
        var metrics = ChipMetrics()
        let available = Set(tables.keys)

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
            case Group.cpu where sub == Group.cpuCores:
                guard let core = CPUCoreChannel(name),
                      let key = core.tableKey(accClusters: accClusters, available: available),
                      let table = tables[key],
                      let part = FrequencyTable.weighted(states: states(ch, api), table: table) else { continue }
                if core == .performance { high.add(part, table) } else { low.add(part, table) }
            case Group.gpu where sub == Group.gpuStates && name == Group.gpuChannel:
                metrics.gpuActive = FrequencyTable.activeFraction(states(ch, api))
                guard let table = tables[Self.gpuTable],
                      let part = FrequencyTable.weighted(states: states(ch, api), table: table) else { continue }
                metrics.gpuMHz = part.time > 0 ? part.sum / part.time : 0
                metrics.gpuMaxMHz = table.max()
            case _ where Group.pmp.contains(group) && sub == Group.pmpEnergy && PowerHistogram.isCPUCluster(name):
                if let w = PowerHistogram.watts(states(ch, api)) { histogram.append(w) }
            case _ where Group.pmp.contains(group) && sub == Group.bandwidth && name.hasSuffix(" RD+WR"):
                if let v = BinHistogram.average(states(ch, api), unit: "GB/s") { lanes.append((name, v)) }
            default:
                continue
            }
        }

        // Kênh tổng "CPU Energy" có thể đứng yên trên M5 → tổng các cụm → biểu đồ phân bố.
        // Không nguồn nào chạy thì để trống: CPU đang chạy không thể là 0 W.
        let candidates = [energy[.cpu], energy[.cpuCluster]]
            .map { $0.flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) } } + [histogram.reduce(0, +)]
        metrics.cpuPower = candidates.compactMap { $0 }.first { $0 > 0 }
        metrics.bandwidth = MemoryBandwidth.make(lanes)
        metrics.gpuPower = energy[.gpu].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.anePower = energy[.ane].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.dramPower = energy[.dram].flatMap { EnergyUnit.watts(joules: $0, seconds: seconds) }
        metrics.clusters = [high.frequency(highTitle), low.frequency(lowTitle)].compactMap { $0 }
        return metrics
    }

    /// Cộng dồn các nhân cùng cụm, trọng số là thời gian đang chạy.
    private struct TierSum {
        var time = 0.0, sum = 0.0, maxMHz = 0.0

        mutating func add(_ part: (time: Double, sum: Double), _ table: [Double]) {
            time += part.time
            sum += part.sum
            maxMHz = max(maxMHz, table.max() ?? 0)
        }

        func frequency(_ title: String) -> ClusterFrequency? {
            guard maxMHz > 0 else { return nil }
            return ClusterFrequency(name: title, mhz: time > 0 ? sum / time : 0, maxMHz: maxMHz)
        }
    }

    private func states(_ ch: CFDictionary, _ api: API) -> [(name: String, residency: Int64)] {
        (0..<max(0, api.stateCount(ch))).map {
            (api.stateName(ch, $0)?.takeUnretainedValue() as String? ?? "", api.residency(ch, $0))
        }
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
        // Chỉ đăng ký đúng nhóm con cần dùng để mỗi lần đọc nhẹ nhất.
        for (group, sub) in [(Group.cpu, Group.cpuCores), (Group.gpu, Group.gpuStates)]
            + Group.pmp.flatMap({ [($0, Group.pmpEnergy), ($0, Group.bandwidth)] }) {
            if let extra = api.copyChannels(group as CFString, sub as CFString, 0, 0, 0)?.takeRetainedValue() {
                api.merge(energy, extra, nil)
            }
        }
        var subbed: Unmanaged<CFMutableDictionary>?
        guard let sub = api.subscribe(nil, energy, &subbed, 0, nil), let subbed else {
            failed = true
            return false
        }
        subscription = sub
        subscribed = subbed.takeRetainedValue()
        (tables, accClusters) = Self.readTables()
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
    private static func readTables() -> (tables: [String: [Double]], accClusters: [UInt8]?) {
        var result: [String: [Double]] = [:]
        var clusters: [UInt8]?
        SystemAPI.forEachService(matching: "AppleARMIODevice") { service in
            var nameBuf = [CChar](repeating: 0, count: 128)
            guard IORegistryEntryGetName(service, &nameBuf) == KERN_SUCCESS,
                  ["pmgr", "pmgr-child"].contains(String(cString: nameBuf)) else { return }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any] else { return }
            if clusters == nil, let data = dict["acc-clusters"] as? Data { clusters = [UInt8](data) }
            for (key, value) in dict where key.hasPrefix("voltage-states") {
                guard let data = value as? Data else { continue }
                let table = FrequencyTable.parse([UInt8](data))
                if !table.isEmpty, result[key] == nil { result[key] = table }
            }
        }
        return (result, clusters)
    }

    // MARK: - Chẩn đoán

    /// Tên kênh và bảng tần số thật của máy, để đối chiếu khi số liệu sai trên chip mới.
    func diagnostics() -> [String] {
        guard prepare(), let api, let subscription, let subscribed,
              let sample = api.samples(subscription, subscribed, nil)?.takeRetainedValue(),
              let channels = (sample as NSDictionary)["IOReportChannels"] as? [NSDictionary] else {
            return ["IOReport: không dùng được"]
        }
        var lines = ["acc-clusters: \(accClusters.map { $0.map { String(format: "%02x", $0) }.joined() } ?? "không có")"]
        for key in tables.keys.sorted() {
            let t = tables[key] ?? []
            lines.append("\(key): \(t.count) mức, \(Int(t.min() ?? 0))–\(Int(t.max() ?? 0)) MHz")
        }
        for item in channels {
            let ch = item as CFDictionary
            let path = [api.group(ch), api.subGroup(ch), api.channelName(ch)]
                .map { $0?.takeUnretainedValue() as String? ?? "-" }
            guard path[0] != Group.energy || EnergyChannel.classify(path[2]) != nil else { continue }
            let list = path[0] == Group.energy ? [] : states(ch, api)
            let unit = api.unit(ch)?.takeUnretainedValue() as String? ?? ""
            lines.append(path.joined(separator: " / ") + (list.isEmpty ? " = \(api.integer(ch, 0)) \(unit)"
                : " [\(list.count)]: " + list.map(\.name).joined(separator: " ")))
        }
        return lines + groupNames()
    }

    /// Mọi cặp nhóm / nhóm con mà chip này có, để biết còn đọc thêm được gì.
    private func groupNames() -> [String] {
        typealias CopyAll = @convention(c) (UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
        guard let api, let handle = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW),
              let symbol = dlsym(handle, "IOReportCopyAllChannels"),
              let all = unsafeBitCast(symbol, to: CopyAll.self)(0, 0)?.takeRetainedValue(),
              let channels = (all as NSDictionary)["IOReportChannels"] as? [NSDictionary] else { return [] }
        var count: [String: Int] = [:]
        for item in channels {
            let ch = item as CFDictionary
            let path = [api.group(ch), api.subGroup(ch)].map { $0?.takeUnretainedValue() as String? ?? "-" }
            count[path.joined(separator: " / "), default: 0] += 1
        }
        return ["", "[Nhóm IOReport]"] + count.keys.sorted().map { "\($0) (\(count[$0] ?? 0))" }
    }
}
