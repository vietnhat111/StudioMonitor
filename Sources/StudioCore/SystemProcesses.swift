import Foundation

/// Đọc kết quả `ps` cho các tiến trình của hệ thống (WindowServer, mds…) mà API thường không cho đọc.
public enum SystemProcesses {
    /// Các cột cần: `ps -axo pid=,time=,rss=,comm=`.
    public static let arguments = ["-axo", "pid=,time=,rss=,comm="]

    public struct Row: Equatable, Sendable {
        public let pid: Int32
        /// Thời gian CPU cộng dồn (giây).
        public let cpuSeconds: Double
        public let memoryBytes: UInt64
        public let path: String
        public var name: String { path.split(separator: "/").last.map(String.init) ?? path }

        public init(pid: Int32, cpuSeconds: Double, memoryBytes: UInt64, path: String) {
            self.pid = pid; self.cpuSeconds = cpuSeconds; self.memoryBytes = memoryBytes; self.path = path
        }
    }

    public static func parse(_ text: String) -> [Row] {
        text.split(separator: "\n").compactMap { line in
            // Tên có thể chứa dấu cách nên chỉ tách 3 cột đầu.
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let pid = Int32(parts[0]), let time = seconds(parts[1]), let kb = UInt64(parts[2]) else { return nil }
            return Row(pid: pid, cpuSeconds: time, memoryBytes: kb * 1024, path: parts[3].trimmingCharacters(in: .whitespaces))
        }
    }

    /// "123:45.67", "1:02:33.40" hoặc "2-03:04:05" → giây.
    static func seconds(_ text: Substring) -> Double? {
        let dayParts = text.split(separator: "-", maxSplits: 1)
        guard let clock = dayParts.last else { return nil }
        let days = dayParts.count == 2 ? Double(dayParts[0]) : 0
        var total = 0.0
        for part in clock.split(separator: ":") {
            guard let v = Double(part), v.isFinite, v >= 0 else { return nil }
            total = total * 60 + v
        }
        return days.map { $0 * 86_400 + total }
    }
}

/// Phần GPU của từng tiến trình, từ thời gian GPU cộng dồn mà driver ghi cho mỗi kết nối.
public enum ProcessGPU {
    public struct Client: Equatable, Sendable {
        public let pid: Int32
        public let nanos: UInt64
        public init(pid: Int32, nanos: UInt64) { self.pid = pid; self.nanos = nanos }
    }

    /// `creator`: "pid 412, WindowServer".
    public static func pid(creator: String) -> Int32? {
        guard creator.hasPrefix("pid ") else { return nil }
        return creator.dropFirst(4).split(separator: ",").first.flatMap { Int32($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// % GPU theo pid giữa hai lần đọc; kết nối mới xuất hiện thì chưa có mốc nên bỏ qua.
    public static func percent(previous: [UInt64: Client], current: [UInt64: Client], elapsedNanos: UInt64) -> [Int32: Double] {
        guard elapsedNanos > 0 else { return [:] }
        var out: [Int32: Double] = [:]
        for (id, now) in current {
            guard let before = previous[id], before.pid == now.pid, now.nanos > before.nanos else { continue }
            out[now.pid, default: 0] += Double(now.nanos - before.nanos) / Double(elapsedNanos) * 100
        }
        return out.mapValues { min(100, $0) }
    }
}
