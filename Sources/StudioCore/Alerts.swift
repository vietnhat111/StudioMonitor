import Foundation

public enum UsageLevel: Sendable {
    case normal, warning, critical

    public static func forFraction(_ f: Double) -> UsageLevel {
        if f >= MonitorDefaults.criticalFraction { return .critical }
        if f >= MonitorDefaults.warningFraction { return .warning }
        return .normal
    }

    public static func forCelsius(_ c: Double?) -> UsageLevel {
        guard let c else { return .normal }
        if c >= MonitorDefaults.criticalCelsius { return .critical }
        if c >= MonitorDefaults.warningCelsius { return .warning }
        return .normal
    }
}

public enum AlertKind: String, CaseIterable, Sendable {
    case cpu, memory, temperature
}

public struct AlertThresholds: Codable, Equatable, Sendable {
    public var cpuPercent: Double
    public var memoryPercent: Double
    public var temperatureCelsius: Double

    public init(cpuPercent: Double = MonitorDefaults.cpuAlertPercent,
                memoryPercent: Double = MonitorDefaults.memoryAlertPercent,
                temperatureCelsius: Double = MonitorDefaults.temperatureAlertCelsius) {
        self.cpuPercent = cpuPercent; self.memoryPercent = memoryPercent
        self.temperatureCelsius = temperatureCelsius
    }

    enum CodingKeys: String, CodingKey { case cpuPercent, memoryPercent, temperatureCelsius }

    /// Thiếu khoá nào thì lấy mặc định khoá đó (giữ các ngưỡng anh đã chỉnh).
    public init(from decoder: Decoder) throws {
        let d = AlertThresholds()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            cpuPercent: (try? c.decodeIfPresent(Double.self, forKey: .cpuPercent)) ?? d.cpuPercent,
            memoryPercent: (try? c.decodeIfPresent(Double.self, forKey: .memoryPercent)) ?? d.memoryPercent,
            temperatureCelsius: (try? c.decodeIfPresent(Double.self, forKey: .temperatureCelsius))
                ?? d.temperatureCelsius
        )
    }
}

public struct AlertInputs: Sendable {
    public let cpuFraction: Double
    public let memoryFraction: Double
    public let temperature: Double?
    public init(cpuFraction: Double, memoryFraction: Double, temperature: Double?) {
        self.cpuFraction = cpuFraction; self.memoryFraction = memoryFraction; self.temperature = temperature
    }
}

/// Quyết định khi nào bắn cảnh báo: phải vượt ngưỡng N lần liên tiếp và hết thời gian chờ.
public struct AlertEvaluator: Sendable {
    public let requiredConsecutive: Int
    public let cooldown: TimeInterval
    private var streak: [AlertKind: Int] = [:]
    private var lastFired: [AlertKind: Date] = [:]

    public init(requiredConsecutive: Int = MonitorDefaults.alertConsecutiveSamples,
                cooldown: TimeInterval = MonitorDefaults.alertCooldown) {
        self.requiredConsecutive = max(1, requiredConsecutive)
        self.cooldown = cooldown
    }

    public static func isOver(_ kind: AlertKind, _ input: AlertInputs, _ t: AlertThresholds) -> Bool {
        switch kind {
        case .cpu: return input.cpuFraction * 100 >= t.cpuPercent
        case .memory: return input.memoryFraction * 100 >= t.memoryPercent
        case .temperature:
            guard let temp = input.temperature else { return false }
            return temp >= t.temperatureCelsius
        }
    }

    public mutating func evaluate(_ input: AlertInputs, thresholds: AlertThresholds, now: Date) -> [AlertKind] {
        var fired: [AlertKind] = []
        for kind in AlertKind.allCases {
            guard Self.isOver(kind, input, thresholds) else { streak[kind] = 0; continue }
            let count = (streak[kind] ?? 0) + 1
            streak[kind] = count
            guard count >= requiredConsecutive else { continue }
            if let last = lastFired[kind], now.timeIntervalSince(last) < cooldown { continue }
            lastFired[kind] = now
            fired.append(kind)
        }
        return fired
    }

    public mutating func reset() {
        streak.removeAll(); lastFired.removeAll()
    }
}
