import Foundation

/// Gộp tiến trình con về app chứa nó ("Google Chrome Helper" → "Google Chrome").
public enum AppIdentity {
    static let bundleSuffix = ".app"
    static let webKitPrefix = "com.apple.WebKit"

    /// Đường dẫn app ngoài cùng chứa tệp chạy; nil nếu không nằm trong app nào.
    public static func bundlePath(executable: String?) -> String? {
        guard let executable else { return nil }
        let parts = executable.split(separator: "/", omittingEmptySubsequences: true)
        guard let i = parts.firstIndex(where: { $0.hasSuffix(bundleSuffix) && $0.count > bundleSuffix.count }) else { return nil }
        return "/" + parts[...i].joined(separator: "/")
    }

    public static func name(bundlePath: String?, process: String) -> String {
        if let last = bundlePath?.split(separator: "/").last { return String(last.dropLast(bundleSuffix.count)) }
        return process.hasPrefix(webKitPrefix) ? "Safari và nội dung web" : process
    }
}

/// CPU và điện một app đã dùng trong một khoảng.
public struct AppUsageAmount: Codable, Equatable, Sendable {
    public var cpuSeconds: Double
    /// Jun, chỉ phần CPU (macOS không cho biết phần GPU của từng app).
    public var joules: Double
    public var path: String?

    public init(cpuSeconds: Double = 0, joules: Double = 0, path: String? = nil) {
        self.cpuSeconds = cpuSeconds; self.joules = joules; self.path = path
    }

    enum CodingKeys: String, CodingKey { case cpuSeconds = "c", joules = "j", path = "p" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(cpuSeconds: (try? c.decodeIfPresent(Double.self, forKey: .cpuSeconds)) ?? 0,
                  joules: (try? c.decodeIfPresent(Double.self, forKey: .joules)) ?? 0,
                  path: (try? c.decodeIfPresent(String.self, forKey: .path)) ?? nil)
    }

    mutating func add(_ o: AppUsageAmount) {
        cpuSeconds += o.cpuSeconds; joules += o.joules
        path = path ?? o.path
    }
}

/// Lượng dùng của các app trong một lát thời gian (~10 phút), là đơn vị lưu xuống ổ đĩa.
public struct AppUsageSlice: TimedRecord, Equatable {
    public let time: TimeInterval
    public let apps: [String: AppUsageAmount]
    public init(time: TimeInterval, apps: [String: AppUsageAmount]) { self.time = time; self.apps = apps }
    enum CodingKeys: String, CodingKey { case time = "t", apps = "a" }
}

/// Cộng dồn lượng dùng theo app; mỗi ~10 phút trả ra một lát để lưu.
public struct AppUsageRecorder: Sendable {
    public static let sliceLength: TimeInterval = 600
    /// App dùng ít hơn mức này trong một lát thì bỏ, để tệp nhỏ.
    static let minCPUSeconds = 1.0
    static let maxAppsPerSlice = 25

    private var start: TimeInterval?
    private var apps: [String: AppUsageAmount] = [:]

    public init() {}

    /// `seconds`: khoảng thời gian mà % CPU của các tiến trình được tính trên đó.
    public mutating func add(_ processes: [ProcessUsage], seconds: TimeInterval, at time: TimeInterval) -> AppUsageSlice? {
        if seconds > 0 {
            start = start ?? time - seconds
            for p in processes where p.cpuPercent > 0 || p.watts > 0 {
                apps[p.app, default: AppUsageAmount()].add(
                    AppUsageAmount(cpuSeconds: p.cpuPercent / 100 * seconds, joules: p.watts * seconds, path: p.appPath))
            }
        }
        guard let start, time - start >= Self.sliceLength else { return nil }
        return flush()
    }

    /// Phần đang cộng dở, để hiển thị mà chưa cần lưu.
    public var partial: AppUsageSlice? { start.map { AppUsageSlice(time: $0, apps: apps) } }

    /// Lấy phần đang cộng dở ra để lưu (đủ 10 phút hoặc khi thoát app).
    public mutating func flush() -> AppUsageSlice? {
        defer { start = nil; apps = [:] }
        guard let start else { return nil }
        let kept = apps.filter { $0.value.cpuSeconds >= Self.minCPUSeconds }
            .sorted { $0.value.cpuSeconds > $1.value.cpuSeconds }.prefix(Self.maxAppsPerSlice)
        guard !kept.isEmpty else { return nil }
        return AppUsageSlice(time: start, apps: Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) }))
    }
}

public enum AppUsagePeriod: String, CaseIterable, Identifiable, Sendable {
    case today, week
    public var id: String { rawValue }
    public var title: String { self == .today ? "Hôm nay" : "7 ngày" }

    public func start(now: Date, calendar: Calendar = .current) -> TimeInterval {
        self == .today ? calendar.startOfDay(for: now).timeIntervalSince1970
            : now.timeIntervalSince1970 - HistoryRetention.keep
    }
}

public struct AppUsageTotal: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let path: String?
    public let cpuSeconds: Double
    public let wattHours: Double

    public init(name: String, path: String?, cpuSeconds: Double, wattHours: Double) {
        self.name = name; self.path = path; self.cpuSeconds = cpuSeconds; self.wattHours = wattHours
    }

    /// Xếp theo điện; máy không đọc được điện thì theo thời gian CPU.
    public static func rank(_ slices: [AppUsageSlice], since: TimeInterval, limit: Int) -> [AppUsageTotal] {
        var sum: [String: AppUsageAmount] = [:]
        for s in slices where s.time >= since {
            for (name, amount) in s.apps { sum[name, default: AppUsageAmount()].add(amount) }
        }
        let secondsPerHour = 3_600.0
        return sum.map { AppUsageTotal(name: $0.key, path: $0.value.path, cpuSeconds: $0.value.cpuSeconds,
                                       wattHours: $0.value.joules / secondsPerHour) }
            .sorted { ($0.wattHours, $0.cpuSeconds, $1.name) > ($1.wattHours, $1.cpuSeconds, $0.name) }
            .prefix(max(0, limit)).map { $0 }
    }
}
