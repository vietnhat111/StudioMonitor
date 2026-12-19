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

    public init(cpuAverage: Double?, cpuMax: Double?, hottest: Double?, sensorCount: Int) {
        self.cpuAverage = cpuAverage; self.cpuMax = cpuMax
        self.hottest = hottest; self.sensorCount = sensorCount
    }

    public static let unavailable = TemperatureSummary(cpuAverage: nil, cpuMax: nil, hottest: nil, sensorCount: 0)

    /// Nhiệt độ đại diện hiển thị/cảnh báo: ưu tiên nhân CPU nóng nhất.
    public var primary: Double? { cpuMax ?? hottest }
}

public enum TemperatureClassifier {
    /// Cảm biến die của SoC Apple Silicon có tên chứa "tdie" (vd "PMU tdie3").
    static let cpuMarkers = ["tdie"]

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
        return TemperatureSummary(cpuAverage: avg, cpuMax: cpu.max(),
                                  hottest: valid.map(\.celsius).max(), sensorCount: valid.count)
    }
}
