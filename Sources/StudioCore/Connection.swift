import Foundation

/// Quy tắc đo mạng — một nguồn cho mọi hằng số.
public enum ConnectionRules {
    /// Đo thưa khi không ai xem; đo dày khi đang mở trang Mạng hoặc vừa có lần hỏng.
    public static let idleInterval: TimeInterval = 10
    public static let activeInterval: TimeInterval = 3
    /// Hỏng liên tiếp chừng này lần mới tính là mất mạng.
    public static let failuresToConfirm = 2
    /// Cách lần đo trước quá lâu (máy ngủ): không suy ra gì cho khoảng ở giữa.
    public static let gapLimit: TimeInterval = 90
    /// Vừa mở app hoặc vừa thức dậy, mạng cần thời gian nối lại nên chưa tính là mất mạng.
    public static let settleTime: TimeInterval = 30
    /// Lần đo cũ hơn mức này thì không dùng cho biểu đồ nữa.
    public static let freshness: TimeInterval = 45
    /// Số lần đo gần nhất giữ lại để tính trung bình và dao động.
    public static let recentProbes = 60
    public static let warningLatency = 100.0
    public static let criticalLatency = 250.0
}

/// Một lần đo: thời gian bắt tay TCP (mili giây); nil = không tới được Internet.
public struct NetworkProbe: Equatable, Sendable {
    public let time: TimeInterval
    public let latency: Double?
    /// macOS báo có đường mạng (dây đã cắm, Wi-Fi đã nối).
    public let linkUp: Bool

    public init(time: TimeInterval, latency: Double?, linkUp: Bool = true) {
        self.time = time; self.latency = latency; self.linkUp = linkUp
    }
}

public enum OutageCause: String, Codable, Sendable {
    /// Dây mạng tuột, Wi-Fi rớt.
    case link
    /// Máy vẫn nối với router nhưng không ra được Internet.
    case internet

    public var title: String {
        switch self {
        case .link: return "Mất liên kết (cáp hoặc Wi-Fi)"
        case .internet: return "Mất Internet, mạng nội bộ vẫn nối"
        }
    }
}

/// Một lần mất mạng.
public struct NetworkOutage: TimedRecord, Equatable, Identifiable {
    public var id: TimeInterval { time }
    public let time: TimeInterval
    public var end: TimeInterval
    public let cause: OutageCause
    public var duration: TimeInterval { max(0, end - time) }

    public init(time: TimeInterval, end: TimeInterval, cause: OutageCause) {
        self.time = time; self.end = end; self.cause = cause
    }

    enum CodingKeys: String, CodingKey { case time = "t", end = "e", cause = "c" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = try c.decode(TimeInterval.self, forKey: .time)
        end = ((try? c.decodeIfPresent(TimeInterval.self, forKey: .end)) ?? nil) ?? time
        cause = ((try? c.decodeIfPresent(OutageCause.self, forKey: .cause)) ?? nil) ?? .internet
    }
}

/// Nhận ra lúc mất mạng từ chuỗi lần đo; bỏ qua lúc máy ngủ và vài giây sau khi thức dậy.
public struct OutageDetector: Sendable {
    public private(set) var ongoing: NetworkOutage?
    private var failures = 0
    private var firstFailure: NetworkProbe?
    private var lastTime: TimeInterval?
    private var settleUntil: TimeInterval = 0

    public init() {}

    /// Thêm một lần đo; trả về lần mất mạng vừa kết thúc (nếu có).
    public mutating func add(_ p: NetworkProbe) -> NetworkOutage? {
        var finished: NetworkOutage?
        let step = lastTime.map { p.time - $0 }
        if step == nil || step! < 0 || step! > ConnectionRules.gapLimit {
            finished = close()
            settleUntil = p.time + ConnectionRules.settleTime
        }
        lastTime = p.time

        guard p.latency == nil else {
            settleUntil = 0
            if var done = ongoing { done.end = p.time; finished = done }
            reset()
            return finished
        }
        guard p.time >= settleUntil else { return finished }
        failures += 1
        if firstFailure == nil { firstFailure = p }
        if failures >= ConnectionRules.failuresToConfirm, let first = firstFailure {
            ongoing = NetworkOutage(time: first.time, end: p.time, cause: first.linkUp ? .internet : .link)
        }
        return finished
    }

    /// Chốt lần đang diễn ra tại lần đo cuối (máy ngủ, thoát app, tắt đo).
    public mutating func close() -> NetworkOutage? {
        defer { reset() }
        return ongoing
    }

    /// 1 = đang mất mạng, 0 = có mạng, nil = chưa biết (chưa đo, vừa thức dậy, số đo đã cũ).
    public func offlineFraction(at now: TimeInterval) -> Double? {
        guard let lastTime, now - lastTime <= ConnectionRules.freshness, now >= settleUntil || ongoing != nil else { return nil }
        return ongoing == nil ? 0 : 1
    }

    private mutating func reset() {
        ongoing = nil; failures = 0; firstFailure = nil
    }
}

public struct LatencyStats: Equatable, Sendable {
    public let average: Double
    public let worst: Double
    /// Dao động: chênh lệch trung bình giữa hai lần đo liền nhau.
    public let jitter: Double?

    /// nil nếu chưa lần nào đo được.
    public static func make(_ probes: [NetworkProbe]) -> LatencyStats? {
        let values = probes.compactMap(\.latency).filter(\.isFinite)
        guard let worst = values.max() else { return nil }
        let steps = zip(values, values.dropFirst()).map { abs($1 - $0) }
        return LatencyStats(average: values.reduce(0, +) / Double(values.count), worst: worst,
                            jitter: steps.isEmpty ? nil : steps.reduce(0, +) / Double(steps.count))
    }

    /// Tỉ lệ lần đo không tới được Internet (0…1).
    public static func failedFraction(_ probes: [NetworkProbe]) -> Double {
        probes.isEmpty ? 0 : Double(probes.filter { $0.latency == nil }.count) / Double(probes.count)
    }
}

extension UsageLevel {
    public static func forLatency(_ ms: Double?) -> UsageLevel {
        guard let ms else { return .normal }
        if ms >= ConnectionRules.criticalLatency { return .critical }
        if ms >= ConnectionRules.warningLatency { return .warning }
        return .normal
    }
}

/// Một ô trên dải lịch sử kết nối.
public enum ConnectionCell: Equatable, Sendable { case unknown, good, slow, down }

public enum ConnectionStrip {
    public static let cellCount = 60

    /// Gộp `slots` (cũ → mới) thành dải ô. `total`: số ô của khoảng đang xem; thiếu thì phần cũ là "chưa có số liệu".
    public static func cells(_ slots: [HistoryBucket?], total: Int, count: Int = cellCount) -> [ConnectionCell] {
        guard count > 0, total > 0 else { return [] }
        let kept = Array(slots.suffix(total))
        let padded = Array(repeating: HistoryBucket?.none, count: total - kept.count) + kept
        let n = min(count, total)
        return (0..<n).map { i in
            let group = padded[(i * total / n)..<((i + 1) * total / n)].compactMap { $0 }
            let offline = group.compactMap(\.offline)
            guard let worst = offline.max() else { return .unknown }
            if worst > 0 { return .down }
            let latency = group.compactMap(\.latency).max()
            return UsageLevel.forLatency(latency) == .normal ? .good : .slow
        }
    }

    /// Phần thời gian có mạng (0…1); nil khi chưa có số liệu.
    public static func uptime(_ slots: [HistoryBucket?]) -> Double? {
        HistoryDownsampler.average(slots) { $0.offline }.map { min(1, max(0, 1 - $0)) }
    }

    /// "99,95%"; chỉ ghi 100% khi thật sự không mất lần nào.
    public static func uptimeText(_ fraction: Double) -> String {
        if fraction >= 1 { return "100%" }
        return Format.decimal(((fraction * 10_000).rounded(.down)) / 100, 2) + "%"
    }
}

/// Thông tin Wi-Fi đang nối (đọc từ CoreWLAN, giữ mã số gốc để lõi tự dịch).
public struct WiFiInfo: Equatable, Sendable {
    public let rssi: Int
    public let noise: Int
    public let channel: Int
    public let bandCode: Int
    public let widthCode: Int
    public let megabits: Double
    public let securityCode: Int
    public let phyCode: Int

    public init(rssi: Int, noise: Int, channel: Int, bandCode: Int, widthCode: Int, megabits: Double, securityCode: Int, phyCode: Int) {
        self.rssi = rssi; self.noise = noise; self.channel = channel; self.bandCode = bandCode; self.widthCode = widthCode
        self.megabits = megabits; self.securityCode = securityCode; self.phyCode = phyCode
    }

    public var level: UsageLevel { rssi >= -65 ? .normal : (rssi >= -75 ? .warning : .critical) }

    public var signalText: String {
        let word: String
        switch level {
        case .normal: word = "Mạnh"
        case .warning: word = "Trung bình"
        case .critical: word = "Yếu"
        }
        return "\(word) · \(rssi) dBm"
    }

    public var channelText: String {
        let band = [1: "2,4 GHz", 2: "5 GHz", 3: "6 GHz"][bandCode]
        let width = [1: "20 MHz", 2: "40 MHz", 3: "80 MHz", 4: "160 MHz", 5: "320 MHz"][widthCode]
        return (["\(channel)"] + [band, width.map { "độ rộng \($0)" }].compactMap { $0 }).joined(separator: " · ")
    }

    public var standardText: String? {
        [4: "Wi-Fi 4", 5: "Wi-Fi 5", 6: bandCode == 3 ? "Wi-Fi 6E" : "Wi-Fi 6", 7: "Wi-Fi 7"][phyCode]
    }

    public var securityText: String {
        switch securityCode {
        case 0: return "Mạng mở (không mã hoá)"
        case 1, 6: return "WEP (cũ, không an toàn)"
        case 2, 3: return "WPA (cũ)"
        case 4, 5: return "WPA2"
        case 7, 8, 9, 10: return "WPA2 doanh nghiệp"
        case 11: return "WPA3"
        case 12: return "WPA3 doanh nghiệp"
        case 13: return "WPA2/WPA3"
        case 14, 15: return "OWE (mã hoá, không mật khẩu)"
        default: return "Không rõ"
        }
    }
}

public struct NetworkDetails: Equatable, Sendable {
    public var router: String?
    public var dns: [String]
    /// Đường ra Internet đang đi qua VPN.
    public var viaVPN: Bool
    /// Tốc độ cổng mạng dây (bit/giây).
    public var wiredSpeed: UInt64?
    public var wifi: WiFiInfo?

    public init(router: String? = nil, dns: [String] = [], viaVPN: Bool = false, wiredSpeed: UInt64? = nil, wifi: WiFiInfo? = nil) {
        self.router = router; self.dns = dns; self.viaVPN = viaVPN; self.wiredSpeed = wiredSpeed; self.wifi = wifi
    }

    public static func isVPN(interface name: String) -> Bool {
        ["utun", "ppp", "ipsec", "tun", "tap"].contains { name.hasPrefix($0) }
    }
}
