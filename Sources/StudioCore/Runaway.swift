import Foundation

public enum RunawayRules {
    /// Trung bình từ chừng này lõi CPU trở lên mới coi là tốn.
    public static let minCores = 0.8
    public static let minuteChoices = [10, 30, 60]
    public static let defaultMinutes = 30
    /// Hạ xuống dưới mức trong thời gian ngắn hơn thế này thì vẫn tính là một đợt.
    static let dipTolerance: TimeInterval = 120
    /// Mất số liệu lâu hơn mức này (máy ngủ) thì tính lại từ đầu.
    static let maxGap: TimeInterval = 60
    /// Cùng một app thì ít nhất chừng này mới nhắc lại.
    static let notifyCooldown: TimeInterval = 3 * 3_600
}

/// Một app chạy ngầm (không mở trước mặt) mà dùng nhiều CPU suốt một thời gian dài.
public struct RunawayApp: TimedRecord, Equatable, Identifiable {
    public var id: String { "\(name)@\(time)" }
    public let time: TimeInterval
    public let end: TimeInterval
    public let name: String
    public let path: String?
    /// Số lõi CPU dùng trung bình.
    public let cores: Double

    public init(time: TimeInterval, end: TimeInterval, name: String, path: String?, cores: Double) {
        self.time = time; self.end = end; self.name = name; self.path = path; self.cores = cores
    }

    public var duration: TimeInterval { max(0, end - time) }
    public var coresText: String { Format.decimal(cores, 1) + " lõi CPU" }

    /// Chỉ đề nghị thoát app người dùng tự cài, không đụng tới phần của macOS.
    public var canQuit: Bool { path.map { !$0.hasPrefix("/System/") && !$0.hasPrefix("/usr/") } ?? false }
}

public struct RunawayDetector: Sendable {
    public struct Update: Equatable, Sendable {
        /// Vừa vượt mức và cần báo.
        public var toNotify: [RunawayApp] = []
        /// Đợt vừa kết thúc, cần lưu lại.
        public var finished: [RunawayApp] = []
    }

    private struct Streak: Sendable {
        var start: TimeInterval
        var lastBusy: TimeInterval
        var cpuSeconds = 0.0
        var covered = 0.0
        /// Phần tính từ lần bận gần nhất; chỉ cộng vào khi app bận trở lại, để lúc app đã nghỉ không kéo trung bình xuống.
        var tailCPU = 0.0
        var tailCovered = 0.0
        var path: String?
        var reached = false
    }

    private var streaks: [String: Streak] = [:]
    private var lastNotified: [String: TimeInterval] = [:]
    private var lastScan: TimeInterval?

    public init() {}

    /// Các app đang vượt mức, tốn nhất trước.
    public var active: [RunawayApp] {
        streaks.filter { $0.value.reached }.map { Self.record($0.key, $0.value) }.sorted { $0.cores > $1.cores }
    }

    /// `frontmost`: tên app đang mở trước mặt — người dùng đang dùng nó nên không tính.
    public mutating func add(_ processes: [ProcessUsage], seconds: TimeInterval, at now: TimeInterval, frontmost: String?,
                             ignored: Set<String>, limit: TimeInterval) -> Update {
        guard seconds > 0 else { return Update() }
        var update = Update()
        if let last = lastScan, now - last > RunawayRules.maxGap || now < last { update.finished += closeAll() }
        lastScan = now

        var cores: [String: Double] = [:], paths: [String: String] = [:]
        for p in processes {
            cores[p.app, default: 0] += p.cpuPercent / 100
            if let path = p.appPath { paths[p.app] = path }
        }
        for (app, c) in cores where c >= RunawayRules.minCores && app != frontmost && !ignored.contains(app) && streaks[app] == nil {
            streaks[app] = Streak(start: now - seconds, lastBusy: now, path: paths[app])
        }
        for (app, old) in streaks {
            var s = old
            let used = cores[app] ?? 0
            let busy = used >= RunawayRules.minCores
            if busy { s.lastBusy = now }
            if app == frontmost || ignored.contains(app) || now - s.lastBusy > RunawayRules.dipTolerance {
                streaks[app] = nil
                if s.reached { update.finished.append(Self.record(app, s)) }
                continue
            }
            s.tailCPU += used * seconds
            s.tailCovered += seconds
            if busy {
                s.cpuSeconds += s.tailCPU; s.covered += s.tailCovered
                s.tailCPU = 0; s.tailCovered = 0
            }
            if busy, !s.reached, now - s.start >= limit, s.cpuSeconds / s.covered >= RunawayRules.minCores {
                s.reached = true
                if now - (lastNotified[app] ?? -.infinity) >= RunawayRules.notifyCooldown {
                    lastNotified[app] = now
                    update.toNotify.append(Self.record(app, s))
                }
            }
            streaks[app] = s
        }
        return update
    }

    /// Đóng mọi đợt (thoát app, tắt tính năng, máy ngủ).
    public mutating func closeAll() -> [RunawayApp] {
        defer { streaks = [:] }
        return active
    }

    private static func record(_ name: String, _ s: Streak) -> RunawayApp {
        RunawayApp(time: s.start, end: s.lastBusy, name: name, path: s.path, cores: s.covered > 0 ? s.cpuSeconds / s.covered : 0)
    }
}

extension RunawayApp {
    /// Nhận xét trên trang Tổng quan.
    public var insight: Insight {
        Insight(key: "runaway-" + name, symbol: "hourglass.badge.plus", title: "\(name) chạy nền dùng nhiều CPU",
                detail: "Trung bình \(coresText) trong \(ThrottleReport.duration(duration)). Xem trang Nhật ký.", tone: .warning)
    }
}
