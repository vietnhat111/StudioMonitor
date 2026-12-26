import Foundation

// Số liệu chip đọc qua IOReport (API riêng của Apple, không cần quyền root):
// tần số từng cụm CPU / GPU và điện năng CPU / GPU / ANE / RAM.
// Phần này chỉ là tính toán thuần để test được; việc gọi API nằm ở service.

/// Tần số trung bình của một cụm nhân trong khoảng lấy mẫu.
public struct ClusterFrequency: Equatable, Sendable, Identifiable {
    public var id: String { name }
    /// Tên hiển thị (vd "Siêu xử lý", "Hiệu năng").
    public let name: String
    public let mhz: Double
    /// Tần số tối đa của cụm (để vẽ thanh tỉ lệ).
    public let maxMHz: Double
    public init(name: String, mhz: Double, maxMHz: Double) { self.name = name; self.mhz = mhz; self.maxMHz = maxMHz }

    public var fraction: Double { maxMHz > 0 ? min(1, mhz / maxMHz) : 0 }
}

public struct ChipMetrics: Equatable, Sendable {
    public var clusters: [ClusterFrequency]
    public var gpuMHz: Double?
    public var gpuMaxMHz: Double?
    /// Phần thời gian GPU chạy giữa hai lần đọc (0…1).
    public var gpuActive: Double?
    /// Watt; nil nếu chip không có kênh tương ứng.
    public var cpuPower: Double?
    public var gpuPower: Double?
    public var anePower: Double?
    public var dramPower: Double?
    /// Băng thông bộ nhớ, ước tính.
    public var bandwidth: MemoryBandwidth?

    public init(clusters: [ClusterFrequency] = [], gpuMHz: Double? = nil, gpuMaxMHz: Double? = nil,
                cpuPower: Double? = nil, gpuPower: Double? = nil, anePower: Double? = nil, dramPower: Double? = nil,
                bandwidth: MemoryBandwidth? = nil) {
        self.clusters = clusters; self.gpuMHz = gpuMHz; self.gpuMaxMHz = gpuMaxMHz
        self.cpuPower = cpuPower; self.gpuPower = gpuPower; self.anePower = anePower; self.dramPower = dramPower; self.bandwidth = bandwidth
    }

    public var isEmpty: Bool {
        clusters.isEmpty && gpuMHz == nil && gpuActive == nil && cpuPower == nil && gpuPower == nil && anePower == nil && dramPower == nil && bandwidth == nil
    }

    /// Tần số CPU chung: trung bình các cụm có tải (để hiện một con số).
    public var cpuMHz: Double? {
        let active = clusters.filter { $0.mhz > 0 }
        guard !active.isEmpty else { return nil }
        return active.map(\.mhz).max()
    }
}

/// Đổi năng lượng IOReport ra Jun theo nhãn đơn vị.
public enum EnergyUnit {
    public static func joules(_ value: Int64, unit: String) -> Double? {
        let v = Double(value)
        switch unit.trimmingCharacters(in: .whitespaces) {
        case "mJ": return v / 1e3
        case "uJ", "µJ": return v / 1e6
        case "nJ": return v / 1e9
        case "J": return v
        default: return nil
        }
    }

    /// Watt trung bình = Jun / giây.
    public static func watts(joules: Double, seconds: Double) -> Double? {
        guard seconds > 0, joules >= 0, joules.isFinite else { return nil }
        return joules / seconds
    }
}

/// Phân loại kênh "Energy Model" theo tên.
public enum EnergyChannel: Equatable, Sendable {
    case cpu, gpu, ane, dram
    /// Tổng của một cụm CPU (M5: "PCPU", "MCPU0", "MCPU1"), dùng khi kênh tổng không chạy.
    case cpuCluster

    public static func classify(_ name: String) -> EnergyChannel? {
        if name.hasSuffix("CPU Energy") { return .cpu }
        if name == "GPU Energy" || name.hasSuffix(" GPU Energy") { return .gpu }
        if name.hasPrefix("ANE") { return .ane }
        if name.hasPrefix("DRAM") { return .dram }
        let chars = Array(name)
        if chars.count >= 4, "PME".contains(chars[0]), String(chars[1...3]) == "CPU", chars[4...].allSatisfy(\.isNumber) {
            return .cpuCluster
        }
        return nil
    }
}

/// Bảng tần số (từ IORegistry "voltage-statesN") và tính tần số trung bình theo thời gian ở từng mức.
public enum FrequencyTable {
    /// Giải mã dữ liệu voltage-states: các cặp UInt32 (tần số, điện áp), little-endian.
    /// Tần số có thể ở Hz (M1–M3) hoặc kHz (M4 trở đi) → đổi về MHz. Bỏ mức 0.
    public static func parse(_ data: [UInt8]) -> [Double] {
        var raw: [Double] = []
        var i = 0
        while i + 8 <= data.count {
            let f = UInt32(data[i]) | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2]) << 16 | UInt32(data[i + 3]) << 24
            raw.append(Double(f))
            i += 8
        }
        let nonZero = raw.filter { $0 > 0 }
        guard let top = nonZero.max() else { return [] }
        let divisor = top > 1e8 ? 1e6 : (top > 1e5 ? 1e3 : 1)
        return nonZero.map { $0 / divisor }
    }

    /// Phần thời gian ở các mức đang chạy (0…1); nil nếu không có số liệu.
    public static func activeFraction(_ states: [(name: String, residency: Int64)]) -> Double? {
        let total = states.reduce(0.0) { $0 + Double(max(0, $1.residency)) }
        guard total > 0 else { return nil }
        return states.filter { !isIdle($0.name) }.reduce(0.0) { $0 + Double(max(0, $1.residency)) } / total
    }

    /// Mức "không chạy" trong bảng trạng thái hiệu năng.
    public static func isIdle(_ state: String) -> Bool {
        let s = state.uppercased()
        return s == "IDLE" || s == "OFF" || s == "DOWN"
    }

    /// Tổng (thời gian, thời gian × MHz) của một nhân ở các mức đang chạy, để cộng dồn nhiều nhân cùng cụm.
    /// Bỏ các mức nghỉ đứng đầu; số mức còn lại ít hơn bảng nghĩa là sai bảng → nil, không đoán.
    public static func weighted(states: [(name: String, residency: Int64)], table: [Double])
        -> (time: Double, sum: Double)? {
        let active = states.drop { isIdle($0.name) }
        guard !table.isEmpty, active.count >= table.count else { return nil }
        var time = 0.0, sum = 0.0
        for (state, mhz) in zip(active, table) {
            let r = Double(max(0, state.residency))
            time += r
            sum += r * mhz
        }
        return (time, sum)
    }
}

/// Loại nhân theo tên kênh IOReport: "ECPU0", "MCPU3", "DIE_0_PCPU1_CPU0".
/// M1–M4: P + E. M5: P (Super) + E. M5 Pro/Max: P (Super) + M (Performance).
public enum CPUCoreChannel: Sendable {
    case efficiency, middle, performance

    public init?(_ channel: String) {
        if channel.contains("PCPU") { self = .performance }
        else if channel.contains("MCPU") { self = .middle }
        else if channel.contains("ECPU") { self = .efficiency }
        else { return nil }
    }

    /// Khoá bảng tần số trong "pmgr". Cụm giữa của M5 Pro/Max có bảng riêng, chỉ biết qua "acc-clusters".
    public func tableKey(accClusters: [UInt8]?, available: Set<String>) -> String? {
        let fromClusters = accClusters.flatMap(Self.parseClusters)
        switch self {
        case .performance: return pick("voltage-states5-sram", fromClusters?.high, available)
        case .efficiency: return pick("voltage-states1-sram", fromClusters?.low, available)
        case .middle: return fromClusters.map(\.low).flatMap { available.contains($0) ? $0 : nil }
        }
    }

    private func pick(_ known: String, _ discovered: String?, _ available: Set<String>) -> String? {
        if available.contains(known) { return known }
        return discovered.flatMap { available.contains($0) ? $0 : nil }
    }

    /// Mỗi mục 8 byte: byte 0 = số thứ tự bảng, byte 1 = hạng cụm (cao hơn = nhanh hơn). Lấy hai hạng cao nhất.
    static func parseClusters(_ data: [UInt8]) -> (low: String, high: String)? {
        let entries = stride(from: 0, to: data.count - data.count % 8, by: 8)
            .map { (rank: data[$0 + 1], key: "voltage-states\(data[$0])-sram") }
            .sorted { $0.rank < $1.rank }
        guard entries.count >= 2 else { return nil }
        return (entries[entries.count - 2].key, entries[entries.count - 1].key)
    }
}

/// Công suất cụm CPU từ biểu đồ phân bố "PMP / Energy" — nguồn dự phòng khi "Energy Model" báo 0 (gặp trên M5).
public enum PowerHistogram {
    /// "EACC0", "PACC0", "MACC1", "PACC0 SRAM".
    public static func isCPUCluster(_ channel: String) -> Bool {
        let name = channel.hasSuffix(" SRAM") ? String(channel.dropLast(5)) : channel
        let chars = Array(name)
        return chars.count >= 4 && chars[0].isUppercase && String(chars[1...3]) == "ACC"
            && chars[4...].allSatisfy(\.isNumber)
    }

    public static func watts(_ states: [(name: String, residency: Int64)]) -> Double? {
        BinHistogram.average(states, unit: "W")
    }
}

/// Trung bình có trọng số của một biểu đồ phân bố ("0.250W", "8GB/s"…); ngăn thấp nhất là lúc nghỉ, tính 0.
public enum BinHistogram {
    public static func average(_ states: [(name: String, residency: Int64)], unit: String) -> Double? {
        guard states.count >= 2 else { return nil }
        var total = 0.0, sum = 0.0
        for (i, s) in states.enumerated() {
            let name = s.name.replacingOccurrences(of: " ", with: "")
            guard name.hasSuffix(unit), let bin = Double(name.dropLast(unit.count)), bin >= 0, s.residency >= 0
            else { return nil }
            total += Double(s.residency)
            if i > 0 { sum += bin * Double(s.residency) }
        }
        return total > 0 ? sum / total : 0
    }
}

/// Băng thông bộ nhớ thống nhất (GB/s), ước tính từ biểu đồ phân bố "DCS BW" của chip.
/// Mỗi kênh chỉ đo tới 32 GB/s nên khi GPU tải nặng số thật có thể cao hơn.
public struct MemoryBandwidth: Equatable, Sendable {
    public let total: Double
    public let cpu: Double
    public let gpu: Double
    public init(total: Double, cpu: Double, gpu: Double) { self.total = total; self.cpu = cpu; self.gpu = gpu }

    static let lane = " RD+WR"

    /// `lanes`: (tên kênh, GB/s). Có kênh từng khối thì bỏ kênh gộp "AMCC" để khỏi đếm hai lần;
    /// chip nhiều đế (Ultra) có từ hai kênh gộp thì tổng lấy từ các kênh gộp.
    public static func make(_ lanes: [(name: String, gbps: Double)]) -> MemoryBandwidth? {
        let both = lanes.filter { $0.name.hasSuffix(lane) }
        let aggregates = both.filter { $0.name.hasPrefix("AMCC") }
        let parts = both.filter { !$0.name.hasPrefix("AMCC") }
        guard !both.isEmpty else { return nil }
        func sum(_ x: [(name: String, gbps: Double)]) -> Double { x.reduce(0) { $0 + $1.gbps } }
        let cpu = parts.filter { PowerHistogram.isCPUCluster(String($0.name.dropLast(lane.count))) }
        let gpu = parts.filter { $0.name.hasPrefix("AGX") }
        let total = aggregates.count >= 2 || parts.isEmpty ? sum(aggregates) : sum(parts)
        return MemoryBandwidth(total: total, cpu: sum(cpu), gpu: sum(gpu))
    }

    public static func format(_ gbps: Double) -> String { Format.decimal(gbps, gbps < 10 ? 1 : 0) + " GB/s" }
}

/// Năng lượng đã dùng tính từ chuỗi công suất theo ô thời gian.
public enum EnergyEstimate {
    /// Wh = Σ(W × giây mỗi ô) / 3600; ô trống bỏ qua.
    public static func wattHours(_ watts: [Double?], slotSeconds: Double) -> Double? {
        let valid = watts.compactMap { $0 }.filter { $0.isFinite && $0 >= 0 }
        guard !valid.isEmpty, slotSeconds > 0 else { return nil }
        return valid.reduce(0, +) * slotSeconds / 3600
    }

    /// "350 Wh" hoặc "1,24 kWh".
    public static func format(_ wh: Double?) -> String {
        guard let wh else { return Format.placeholder }
        if wh >= 1000 { return Format.decimal(wh / 1000, 2) + " kWh" }
        return Format.decimal(wh, wh >= 100 ? 0 : 1) + " Wh"
    }
}

/// Tên quạt: theo SMC (F0ID) nếu có, không thì Mac có 2 quạt gọi Trái / Phải.
public enum FanNames {
    /// F{i}ID: 4 byte (loại, vùng, vị trí, dự phòng) + 12 byte tên ASCII.
    public static func parseID(_ bytes: [UInt8]) -> String? {
        guard bytes.count > 4 else { return nil }
        let chars = bytes.dropFirst(4).prefix { $0 != 0 }.filter { $0 >= 0x20 && $0 < 0x7F }
        let s = String(decoding: chars, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? nil : s
    }

    public static func title(index: Int, count: Int, smcName: String?) -> String {
        let lower = smcName?.lowercased() ?? ""
        if lower.contains("left") { return "Quạt trái" }
        if lower.contains("right") { return "Quạt phải" }
        if lower.contains("center") || lower.contains("middle") { return "Quạt giữa" }
        if count == 2 { return index == 0 ? "Quạt trái" : "Quạt phải" }
        if count == 1 { return "Quạt" }
        return "Quạt \(index + 1)"
    }
}
