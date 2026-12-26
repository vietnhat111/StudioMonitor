import Foundation

/// Mức áp lực nhiệt do macOS công bố (com.apple.system.thermalpressurelevel).
/// Từ `heavy` trở lên hệ thống chủ động giảm tốc CPU/GPU.
public enum ThermalPressure: Int, Comparable, Sendable {
    case nominal = 0, moderate = 1, heavy = 2, trapping = 3, sleeping = 4

    public init?(state: UInt64) {
        guard state <= 4 else { return nil }
        self.init(rawValue: Int(state))
    }

    public static func < (a: ThermalPressure, b: ThermalPressure) -> Bool { a.rawValue < b.rawValue }

    public var isThrottling: Bool { self >= .heavy }

    public var title: String {
        switch self {
        case .nominal: return "Bình thường"
        case .moderate: return "Hơi cao"
        case .heavy: return "Cao, đang giảm xung"
        case .trapping: return "Rất cao, giảm xung mạnh"
        case .sleeping: return "Nguy hiểm, máy sắp tự ngủ"
        }
    }

    public var level: UsageLevel {
        switch self {
        case .nominal: return .normal
        case .moderate: return .warning
        default: return .critical
        }
    }
}

/// Một đợt máy bị giảm tốc liên tục.
public struct ThrottleEpisode: Equatable, Sendable, Identifiable {
    public var id: TimeInterval { start }
    public let start: TimeInterval
    public let end: TimeInterval
    /// Tổng số giây thật sự bị giảm tốc trong đợt.
    public let seconds: Double
    public let peakTemperature: Double?
    public let peakFanRPM: Double?
    public let averageCPU: Double
    public let averageGPU: Double?

    /// Phần đang tải nặng hơn lúc đó, để gợi ý nguyên nhân.
    public var cause: String {
        guard let gpu = averageGPU else { return averageCPU >= 0.5 ? "CPU tải cao" : "Tải không cao" }
        if averageCPU >= 0.5 && gpu >= 0.5 { return "CPU và GPU cùng tải cao" }
        if averageCPU >= 0.5 { return "CPU tải cao" }
        if gpu >= 0.5 { return "GPU tải cao" }
        return "Tải không cao, kiểm tra thông gió"
    }
}

/// Tổng kết giảm tốc từ lịch sử theo phút.
public struct ThrottleReport: Equatable, Sendable {
    public let totalSeconds: Double
    /// Mới nhất trước.
    public let episodes: [ThrottleEpisode]
    /// Số phút có theo dõi áp lực nhiệt (bản cũ chưa ghi trường này).
    public let trackedMinutes: Int

    public static let empty = ThrottleReport(totalSeconds: 0, episodes: [], trackedMinutes: 0)
    /// Hai phút giảm tốc cách nhau không quá mức này thì tính chung một đợt.
    static let maxGap: TimeInterval = 180

    public static func make(_ buckets: [HistoryBucket]) -> ThrottleReport {
        let tracked = buckets.filter { $0.throttled != nil }
        let hot = tracked.filter { ($0.throttled ?? 0) > 0 }.sorted { $0.time < $1.time }
        let width = HistoryRetention.bucketWidth
        var groups: [[HistoryBucket]] = []
        for b in hot {
            if let last = groups.last?.last, b.time - last.time <= maxGap {
                groups[groups.count - 1].append(b)
            } else {
                groups.append([b])
            }
        }
        let episodes = groups.map { g -> ThrottleEpisode in
            let gpu = g.compactMap(\.gpu)
            return ThrottleEpisode(
                start: g[0].time, end: g[g.count - 1].time + width,
                seconds: g.reduce(0) { $0 + min(1, $1.throttled ?? 0) * width },
                peakTemperature: g.compactMap(\.temperature).max(),
                peakFanRPM: g.compactMap(\.fan).max(),
                averageCPU: g.map(\.cpu).reduce(0, +) / Double(g.count),
                averageGPU: gpu.isEmpty ? nil : gpu.reduce(0, +) / Double(gpu.count))
        }
        return ThrottleReport(totalSeconds: episodes.reduce(0) { $0 + $1.seconds },
                              episodes: episodes.reversed(), trackedMinutes: tracked.count)
    }

    /// 45 → "45 giây", 600 → "10 phút".
    public static func duration(_ seconds: Double) -> String {
        seconds < 60 ? "\(Int(seconds.rounded())) giây" : InsightEngine.duration(Int((seconds / 60).rounded()))
    }
}
