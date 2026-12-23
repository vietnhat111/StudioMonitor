import Foundation

public struct TemperatureReading: Equatable, Sendable {
    public let name: String
    public let celsius: Double
    public init(name: String, celsius: Double) { self.name = name; self.celsius = celsius }
}

public struct TemperatureSummary: Equatable, Sendable {
    public let cpuAverage: Double?
    public let cpuMax: Double?
    public let hottest: Double?
    public let sensorCount: Int
    /// Các cảm biến nóng nhất, tên đã dịch, giảm dần, không trùng tên.
    public let top: [TemperatureReading]
    /// Tất cả cảm biến, chia nhóm (CPU, SoC, SSD…), mỗi nhóm có trung bình và nóng nhất.
    public let groups: [SensorGroup]

    public init(cpuAverage: Double?, cpuMax: Double?, hottest: Double?, sensorCount: Int,
                top: [TemperatureReading] = [], groups: [SensorGroup] = []) {
        self.cpuAverage = cpuAverage; self.cpuMax = cpuMax
        self.hottest = hottest; self.sensorCount = sensorCount; self.top = top; self.groups = groups
    }

    public var gpuMax: Double? { groups.first { $0.kind == .gpu }?.max }

    /// Nhiệt độ SSD (nóng nhất trong nhóm SSD).
    public var ssd: Double? { groups.first { $0.kind == .ssd }?.max }

    public static let unavailable = TemperatureSummary(cpuAverage: nil, cpuMax: nil, hottest: nil, sensorCount: 0)

    /// Nhiệt độ đại diện hiển thị/cảnh báo: chỗ nóng nhất trong các nhân CPU và GPU.
    public var primary: Double? { [cpuMax, gpuMax].compactMap { $0 }.max() ?? hottest }
}

/// Nhiệt độ nào hiện trên thanh menu.
public enum TemperatureSource: String, CaseIterable, Identifiable, Sendable {
    case hottest, cpuHottest, cpuAverage, gpuHottest

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .hottest: return "Nóng nhất (CPU và GPU)"
        case .cpuHottest: return "CPU nóng nhất"
        case .cpuAverage: return "CPU trung bình"
        case .gpuHottest: return "GPU nóng nhất"
        }
    }

    /// Máy không có cảm biến đã chọn thì dùng số nóng nhất, không để trống.
    public func value(_ t: TemperatureSummary) -> Double? {
        switch self {
        case .hottest: return t.primary
        case .cpuHottest: return t.cpuMax ?? t.primary
        case .cpuAverage: return t.cpuAverage ?? t.primary
        case .gpuHottest: return t.gpuMax ?? t.primary
        }
    }
}

public enum SensorGroupKind: String, CaseIterable, Sendable {
    case cpu, gpu, die, soc, ssd, battery, other

    public var title: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .die: return "Đế chip"
        case .soc: return "SoC"
        case .ssd: return "SSD"
        case .battery: return "Pin"
        case .other: return "Khác"
        }
    }
}

public struct SensorGroup: Equatable, Sendable, Identifiable {
    public var id: String { kind.rawValue }
    public let kind: SensorGroupKind
    public let readings: [TemperatureReading]
    public init(kind: SensorGroupKind, readings: [TemperatureReading]) { self.kind = kind; self.readings = readings }

    public var average: Double? {
        readings.isEmpty ? nil : readings.map(\.celsius).reduce(0, +) / Double(readings.count)
    }
    public var max: Double? { readings.map(\.celsius).max() }
}

/// Dịch tên cảm biến Apple Silicon sang tên dễ hiểu.
public enum SensorNames {
    static let cpuTitle = "Lõi CPU"
    private static let rules: [(marker: String, title: String)] = [
        ("tdie", cpuTitle),
        ("tdev", "SoC"),
        ("nand", "SSD"),
        ("battery", "Pin"),
        ("tcal", "Hiệu chuẩn"),
    ]

    public static func pretty(_ raw: String) -> String {
        let lower = raw.lowercased()
        guard let rule = rules.first(where: { lower.contains($0.marker) }) else { return raw }
        let digits = String(raw.reversed().prefix { $0.isNumber }.reversed())
        return digits.isEmpty ? rule.title : "\(rule.title) \(digits)"
    }

    /// Nhóm của cảm biến theo tên gốc; cảm biến hiệu chuẩn (tcal) không phải nhiệt độ thật → nil.
    public static func group(_ raw: String) -> SensorGroupKind? {
        let lower = raw.lowercased()
        if lower.contains("tcal") { return nil }
        if lower.contains("tdie") { return .cpu }
        if lower.contains("tdev") { return .soc }
        if lower.contains("nand") { return .ssd }
        if lower.contains("battery") { return .battery }
        return .other
    }
}

public enum TemperatureClassifier {
    public static let topCount = 8

    public static func isValid(_ celsius: Double) -> Bool {
        celsius.isFinite && celsius >= MonitorDefaults.minValidCelsius && celsius <= MonitorDefaults.maxValidCelsius
    }

    /// `readings`: cảm biến HID, tên gốc. `cores`: cảm biến trong nhân đọc từ SMC, tên đã đẹp.
    /// Có cảm biến nhân thì "tdie" được xếp đúng là đế chip; không có thì dùng tạm "tdie" làm nhiệt độ CPU.
    public static func summarize(_ readings: [TemperatureReading], cores: CoreTemperatures = CoreTemperatures())
        -> TemperatureSummary {
        let hasCores = !cores.cpu.isEmpty
        var byGroup: [SensorGroupKind: [String: Double]] = [:]
        var count = 0
        func add(_ kind: SensorGroupKind, _ name: String, _ celsius: Double) {
            count += 1
            byGroup[kind, default: [:]][name] = max(byGroup[kind]?[name] ?? -.infinity, celsius)
        }
        for r in cores.cpu where isValid(r.celsius) { add(.cpu, r.name, r.celsius) }
        for r in cores.gpu where isValid(r.celsius) { add(.gpu, r.name, r.celsius) }
        var fallbackCPU: [Double] = []
        for r in readings where isValid(r.celsius) {
            guard let kind = SensorNames.group(r.name) else { continue } // bỏ cảm biến hiệu chuẩn
            let name = SensorNames.pretty(r.name)
            if kind == .cpu && hasCores {
                add(.die, name.replacingOccurrences(of: SensorNames.cpuTitle, with: SensorGroupKind.die.title), r.celsius)
            } else {
                if kind == .cpu { fallbackCPU.append(r.celsius) }
                add(kind, name, r.celsius)
            }
        }
        guard count > 0 else { return .unavailable }

        let cpu = hasCores ? cores.cpu.map(\.celsius).filter(isValid) : fallbackCPU
        let all = byGroup.values.flatMap { $0 }.map { TemperatureReading(name: $0.key, celsius: $0.value) }
        let top = all.sorted { $0.celsius != $1.celsius ? $0.celsius > $1.celsius : $0.name < $1.name }.prefix(topCount)
        // Nhân CPU giữ thứ tự cụm (Siêu nhân rồi Hiệu năng); nhóm khác sắp theo số tự nhiên.
        let order = Dictionary(cores.cpu.enumerated().map { ($0.element.name, $0.offset) }, uniquingKeysWith: { a, _ in a })
        let groups = SensorGroupKind.allCases.compactMap { kind -> SensorGroup? in
            guard let map = byGroup[kind] else { return nil }
            let list = map.map { TemperatureReading(name: $0.key, celsius: $0.value) }.sorted {
                if let a = order[$0.name], let b = order[$1.name] { return a < b }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return SensorGroup(kind: kind, readings: list)
        }
        return TemperatureSummary(cpuAverage: cpu.isEmpty ? nil : cpu.reduce(0, +) / Double(cpu.count), cpuMax: cpu.max(),
                                  hottest: all.map(\.celsius).max(), sensorCount: count, top: Array(top), groups: groups)
    }
}
