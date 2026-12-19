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

    public init(cpuAverage: Double?, cpuMax: Double?, hottest: Double?, sensorCount: Int,
                top: [TemperatureReading] = []) {
        self.cpuAverage = cpuAverage; self.cpuMax = cpuMax
        self.hottest = hottest; self.sensorCount = sensorCount; self.top = top
    }

    public static let unavailable = TemperatureSummary(cpuAverage: nil, cpuMax: nil, hottest: nil, sensorCount: 0)

    /// Nhiệt độ đại diện hiển thị/cảnh báo: ưu tiên nhân CPU nóng nhất.
    public var primary: Double? { cpuMax ?? hottest }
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
                                  top: Array(top))
    }
}
