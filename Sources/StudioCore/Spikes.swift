import Foundation

/// Lý do một đợt được ghi vào nhật ký.
public enum SpikeReason: String, CaseIterable, Codable, Sendable {
    case cpu, gpu, temperature, fan

    public var title: String {
        switch self {
        case .cpu: return "CPU tải cao"
        case .gpu: return "GPU tải cao"
        case .temperature: return "nhiệt độ cao"
        case .fan: return "quạt quay nhanh"
        }
    }
}

public enum SpikeRules {
    public static let cpuFraction = 0.5
    public static let gpuFraction = 0.7
    public static let celsius = MonitorDefaults.warningCelsius
    /// Mức quay trong dải tối thiểu…tối đa của quạt.
    public static let fanFraction = 0.3
    /// Phải kéo dài ít nhất chừng này mới ghi.
    static let minDuration: TimeInterval = 8
    /// Lắng xuống chừng này thì coi là hết đợt.
    static let quiet: TimeInterval = 20
    /// Mất số liệu lâu hơn mức này (máy ngủ) thì đóng đợt.
    static let maxGap: TimeInterval = 60

    static func reasons(_ s: MetricsSnapshot) -> Set<SpikeReason> {
        var out = Set<SpikeReason>()
        if s.cpuTotal >= cpuFraction { out.insert(.cpu) }
        if (s.gpu?.device ?? 0) >= gpuFraction { out.insert(.gpu) }
        if (s.temperatures.primary ?? 0) >= celsius { out.insert(.temperature) }
        if (s.fans.compactMap(\.fraction).max() ?? 0) >= fanFraction { out.insert(.fan) }
        return out
    }
}

public struct SpikeApp: Codable, Equatable, Sendable {
    public let name: String
    /// Số lõi CPU dùng trung bình trong đợt (1 = một lõi chạy hết sức).
    public let cores: Double
    public init(name: String, cores: Double) { self.name = name; self.cores = cores }
}

/// Một đợt máy bận: từ lúc vượt mức tới lúc lắng xuống.
public struct SpikeEpisode: TimedRecord, Equatable, Identifiable {
    public var id: TimeInterval { time }
    public let time: TimeInterval
    public let end: TimeInterval
    public let reasons: [SpikeReason]
    public let peakCPU: Double
    public let peakGPU: Double?
    public let peakTemperature: Double?
    public let peakFanRPM: Double?
    public let peakPower: Double?
    public let apps: [SpikeApp]
    /// App dùng GPU nhiều nhất; `cores` ở đây là phần GPU (1 = cả GPU). nil ở bản ghi cũ.
    public let gpuApps: [SpikeApp]?

    public init(time: TimeInterval, end: TimeInterval, reasons: [SpikeReason], peakCPU: Double, peakGPU: Double? = nil,
                peakTemperature: Double? = nil, peakFanRPM: Double? = nil, peakPower: Double? = nil, apps: [SpikeApp] = [],
                gpuApps: [SpikeApp]? = nil) {
        self.time = time; self.end = end; self.reasons = reasons; self.peakCPU = peakCPU; self.peakGPU = peakGPU
        self.peakTemperature = peakTemperature; self.peakFanRPM = peakFanRPM; self.peakPower = peakPower; self.apps = apps
        self.gpuApps = gpuApps
    }

    public var duration: TimeInterval { max(0, end - time) }

    /// "CPU tải cao, máy nóng".
    public var title: String {
        let text = reasons.map(\.title).joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// App dùng dưới mức này thì chưa đủ để coi là nguyên nhân.
    static let minCores = 0.2
    static let minGPUShare = 0.1

    /// Câu giải thích app nào gây ra.
    public var cause: String {
        let cpu = apps.filter { $0.cores >= Self.minCores }.map { "\($0.name) (\(Format.decimal($0.cores, 1)) lõi)" }
        guard reasons.contains(.gpu) else {
            return cpu.isEmpty ? "Không xác định được app, có thể do tiến trình của macOS" : cpu.joined(separator: ", ")
        }
        let gpu = (gpuApps ?? []).filter { $0.cores >= Self.minGPUShare }
            .map { "\($0.name) (GPU \(Format.percentRounded($0.cores)))" }
        let all = gpu + (reasons.contains(.cpu) ? cpu : [])
        return all.isEmpty ? "Không xác định được app dùng GPU" : all.joined(separator: ", ")
    }
}

/// Nhận số liệu liên tục, trả ra một đợt khi nó kết thúc.
public struct SpikeDetector: Sendable {
    static let maxApps = 3

    private var start: TimeInterval?
    private var lastHot: TimeInterval = 0
    private var lastSeen: TimeInterval = 0
    private var reasons = Set<SpikeReason>()
    private var peakCPU = 0.0
    private var peakGPU: Double?, peakTemperature: Double?, peakFan: Double?, peakPower: Double?
    private var cpuSeconds: [String: Double] = [:]
    private var gpuSeconds: [String: Double] = [:]
    private var coveredSeconds = 0.0

    public init() {}

    /// Đợt đang diễn ra (đã đủ lâu để ghi); nil nếu máy đang bình thường.
    public var ongoing: SpikeEpisode? { episode() }

    public mutating func add(_ s: MetricsSnapshot) -> SpikeEpisode? {
        let now = s.timestamp.timeIntervalSince1970
        var finished: SpikeEpisode?
        // Máy ngủ dậy hoặc đồng hồ bị chỉnh lùi: đóng đợt cũ, không nối qua khoảng trống.
        if start != nil, now - lastSeen > SpikeRules.maxGap || now < lastSeen { finished = close() }
        lastSeen = now

        let hot = SpikeRules.reasons(s)
        if hot.isEmpty {
            if start != nil, now - lastHot >= SpikeRules.quiet { finished = close() }
            return finished
        }
        if start == nil { start = now }
        lastHot = now
        reasons.formUnion(hot)
        peakCPU = max(peakCPU, s.cpuTotal)
        peakGPU = Self.larger(peakGPU, s.gpu?.device)
        peakTemperature = Self.larger(peakTemperature, s.temperatures.primary)
        peakFan = Self.larger(peakFan, s.fans.map(\.rpm).max())
        peakPower = Self.larger(peakPower, s.systemPower)
        if s.processSeconds > 0 {
            coveredSeconds += s.processSeconds
            for p in s.processes {
                cpuSeconds[p.app, default: 0] += p.cpuPercent / 100 * s.processSeconds
                gpuSeconds[p.app, default: 0] += p.gpuPercent / 100 * s.processSeconds
            }
        }
        return finished
    }

    /// Đóng đợt đang dở (khi thoát app hoặc tắt nhật ký).
    public mutating func close() -> SpikeEpisode? {
        let done = episode()
        self = SpikeDetector()
        return done
    }

    private func episode() -> SpikeEpisode? {
        guard let start, lastHot - start >= SpikeRules.minDuration else { return nil }
        func top(_ seconds: [String: Double]) -> [SpikeApp] {
            guard coveredSeconds > 0 else { return [] }
            return seconds.filter { $0.value > 0 }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(Self.maxApps)
                .map { SpikeApp(name: $0.key, cores: $0.value / coveredSeconds) }
        }
        return SpikeEpisode(time: start, end: lastHot, reasons: SpikeReason.allCases.filter(reasons.contains),
                            peakCPU: peakCPU, peakGPU: peakGPU, peakTemperature: peakTemperature, peakFanRPM: peakFan,
                            peakPower: peakPower,
                            apps: top(cpuSeconds), gpuApps: top(gpuSeconds))
    }

    private static func larger(_ a: Double?, _ b: Double?) -> Double? {
        guard let a else { return b }
        return b.map { max(a, $0) } ?? a
    }
}
