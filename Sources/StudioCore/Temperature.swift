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

    /// Nhiệt độ SSD (nóng nhất trong nhóm SSD).
    public var ssd: Double? { groups.first { $0.kind == .ssd }?.max }

    public static let unavailable = TemperatureSummary(cpuAverage: nil, cpuMax: nil, hottest: nil, sensorCount: 0)

    /// Nhiệt độ đại diện hiển thị/cảnh báo: ưu tiên nhân CPU nóng nhất.
    public var primary: Double? { cpuMax ?? hottest }
}

public enum SensorGroupKind: String, CaseIterable, Sendable {
    case cpu, soc, ssd, battery, other

    public var title: String {
        switch self {
        case .cpu: return "CPU"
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
    private static let rules: [(marker: String, title: String)] = [
        ("tdie", "Nhân CPU"),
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
    /// Cảm biến die của SoC Apple Silicon có tên chứa "tdie" (vd "PMU tdie3").
    static let cpuMarkers = ["tdie"]
    public static let topCount = 8

    public static func isCPU(_ name: String) -> Bool {
        let lower = name.lowercased()
        return cpuMarkers.contains { lower.contains($0) }
    }

    public static func summarize(_ readings: [TemperatureReading]) -> TemperatureSummary {
        let valid = readings.filter {
            $0.celsius.isFinite
                && $0.celsius >= MonitorDefaults.minValidCelsius
                && $0.celsius <= MonitorDefaults.maxValidCelsius
        }
        guard !valid.isEmpty else { return .unavailable }
        let cpu = valid.filter { isCPU($0.name) }.map(\.celsius)
        let avg = cpu.isEmpty ? nil : cpu.reduce(0, +) / Double(cpu.count)

        var best: [String: Double] = [:]
        for r in valid {
            let name = SensorNames.pretty(r.name)
            best[name] = max(best[name] ?? -.infinity, r.celsius)
        }
        let top = best.map { TemperatureReading(name: $0.key, celsius: $0.value) }
            .sorted { $0.celsius != $1.celsius ? $0.celsius > $1.celsius : $0.name < $1.name }
            .prefix(topCount)

        return TemperatureSummary(cpuAverage: avg, cpuMax: cpu.max(),
                                  hottest: valid.map(\.celsius).max(), sensorCount: valid.count,
                                  top: Array(top), groups: groups(valid))
    }

    /// Chia nhóm, gộp tên trùng (lấy nóng nhất), sắp tên theo số tự nhiên ("Nhân CPU 2" trước "Nhân CPU 10").
    static func groups(_ valid: [TemperatureReading]) -> [SensorGroup] {
        var byGroup: [SensorGroupKind: [String: Double]] = [:]
        for r in valid {
            guard let kind = SensorNames.group(r.name) else { continue }
            let name = SensorNames.pretty(r.name)
            byGroup[kind, default: [:]][name] = Swift.max(byGroup[kind]?[name] ?? -.infinity, r.celsius)
        }
        return SensorGroupKind.allCases.compactMap { kind in
            guard let map = byGroup[kind], !map.isEmpty else { return nil }
            let readings = map.map { TemperatureReading(name: $0.key, celsius: $0.value) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return SensorGroup(kind: kind, readings: readings)
        }
    }
}
