import Foundation

public enum UsageLevel: Sendable {
    case normal, warning, critical

    public static func forFraction(_ f: Double) -> UsageLevel {
        if f >= MonitorDefaults.criticalFraction { return .critical }
        if f >= MonitorDefaults.warningFraction { return .warning }
        return .normal
    }

    public static func forMemory(_ f: Double) -> UsageLevel {
        if f >= MonitorDefaults.memoryCriticalFraction { return .critical }
        if f >= MonitorDefaults.memoryWarningFraction { return .warning }
        return .normal
    }

    /// Ổ đĩa: cam khi còn trống ít hơn ngưỡng cảnh báo, đỏ khi còn một nửa ngưỡng đó.
    public static func forDiskUsed(_ used: Double?) -> UsageLevel {
        guard let used else { return .normal }
        let freePercent = (1 - used) * 100
        if freePercent < MonitorDefaults.diskFreeAlertPercent / 2 { return .critical }
        if freePercent < MonitorDefaults.diskFreeAlertPercent { return .warning }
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
    case cpu, memory, temperature, disk, throttling
}

public struct AlertThresholds: Codable, Equatable, Sendable {
    public var cpuPercent: Double
    public var memoryPercent: Double
    public var temperatureCelsius: Double
    /// Báo khi ổ khởi động chỉ còn trống dưới mức này (%). Từ 1.5.
    public var diskFreePercent: Double

    public init(cpuPercent: Double = MonitorDefaults.cpuAlertPercent,
                memoryPercent: Double = MonitorDefaults.memoryAlertPercent,
                temperatureCelsius: Double = MonitorDefaults.temperatureAlertCelsius,
                diskFreePercent: Double = MonitorDefaults.diskFreeAlertPercent) {
        self.cpuPercent = cpuPercent; self.memoryPercent = memoryPercent
        self.temperatureCelsius = temperatureCelsius; self.diskFreePercent = diskFreePercent
    }

    enum CodingKeys: String, CodingKey { case cpuPercent, memoryPercent, temperatureCelsius, diskFreePercent }

    /// Thiếu khoá nào thì lấy mặc định khoá đó (giữ các ngưỡng anh đã chỉnh).
    public init(from decoder: Decoder) throws {
        let d = AlertThresholds()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            cpuPercent: (try? c.decodeIfPresent(Double.self, forKey: .cpuPercent)) ?? d.cpuPercent,
            memoryPercent: (try? c.decodeIfPresent(Double.self, forKey: .memoryPercent)) ?? d.memoryPercent,
            temperatureCelsius: (try? c.decodeIfPresent(Double.self, forKey: .temperatureCelsius))
                ?? d.temperatureCelsius,
            diskFreePercent: (try? c.decodeIfPresent(Double.self, forKey: .diskFreePercent)) ?? d.diskFreePercent
        )
    }
}

public struct AlertInputs: Sendable {
    public let cpuFraction: Double
    public let memoryFraction: Double
    public let temperature: Double?
    /// Phần trống của ổ khởi động 0…1; nil = không biết.
    public let diskFreeFraction: Double?
    /// macOS đang giảm tốc máy vì nhiệt.
    public let throttling: Bool
    public init(cpuFraction: Double, memoryFraction: Double, temperature: Double?, diskFreeFraction: Double? = nil,
                throttling: Bool = false) {
        self.cpuFraction = cpuFraction; self.memoryFraction = memoryFraction; self.temperature = temperature
        self.diskFreeFraction = diskFreeFraction; self.throttling = throttling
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
        case .disk:
            guard let free = input.diskFreeFraction else { return false }
            return free * 100 <= t.diskFreePercent
        case .throttling: return input.throttling
        }
    }

    public mutating func evaluate(_ input: AlertInputs, thresholds: AlertThresholds, now: Date) -> [AlertKind] {
        var fired: [AlertKind] = []
        for kind in AlertKind.allCases {
            guard Self.isOver(kind, input, thresholds) else { streak[kind] = 0; continue }
            let count = (streak[kind] ?? 0) + 1
            streak[kind] = count
            guard count >= requiredConsecutive else { continue }
            if let last = lastFired[kind], now.timeIntervalSince(last) < cooldown(for: kind) { continue }
            lastFired[kind] = now
            fired.append(kind)
        }
        return fired
    }

    /// Ổ đầy không đổi nhanh → nhắc thưa hơn.
    public func cooldown(for kind: AlertKind) -> TimeInterval {
        kind == .disk ? max(cooldown, MonitorDefaults.diskAlertCooldown) : cooldown
    }

    public mutating func reset() {
        streak.removeAll(); lastFired.removeAll()
    }
}
