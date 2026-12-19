public struct ProcessUsage: Identifiable, Equatable, Sendable {
    public var id: Int32 { pid }
    public let pid: Int32
    public var name: String
    /// 100 = một nhân chạy hết công suất (giống Activity Monitor).
    public let cpuPercent: Double
    public let memoryBytes: UInt64

    public init(pid: Int32, name: String, cpuPercent: Double, memoryBytes: UInt64) {
        self.pid = pid; self.name = name; self.cpuPercent = cpuPercent; self.memoryBytes = memoryBytes
    }
}

public enum ProcessCPU {
    /// % CPU của một tiến trình giữa hai lần đọc thời gian CPU (nano giây).
    public static func percent(previousNanos: UInt64, currentNanos: UInt64, elapsedNanos: UInt64) -> Double {
        guard elapsedNanos > 0, currentNanos >= previousNanos else { return 0 }
        return Double(currentNanos - previousNanos) / Double(elapsedNanos) * 100
    }
}

public enum ProcessSort: String, CaseIterable, Sendable {
    case cpu, memory
}

public enum TopProcesses {
    /// Sắp xếp giảm dần theo tiêu chí chính, hoà thì theo tiêu chí còn lại, rồi theo pid để ổn định.
    public static func rank(_ items: [ProcessUsage], by sort: ProcessSort, limit: Int) -> [ProcessUsage] {
        guard limit > 0 else { return [] }
        let sorted = items.sorted { a, b in
            switch sort {
            case .cpu:
                if a.cpuPercent != b.cpuPercent { return a.cpuPercent > b.cpuPercent }
                if a.memoryBytes != b.memoryBytes { return a.memoryBytes > b.memoryBytes }
            case .memory:
                if a.memoryBytes != b.memoryBytes { return a.memoryBytes > b.memoryBytes }
                if a.cpuPercent != b.cpuPercent { return a.cpuPercent > b.cpuPercent }
            }
            return a.pid < b.pid
        }
        return Array(sorted.prefix(limit))
    }
}

extension TopProcesses {
    /// Gộp top theo CPU và top theo RAM (không trùng) để giao diện tự xếp lại theo cách nào cũng đủ.
    public static func union(_ items: [ProcessUsage], limit: Int) -> [ProcessUsage] {
        var seen = Set<Int32>()
        return (rank(items, by: .cpu, limit: limit) + rank(items, by: .memory, limit: limit))
            .filter { seen.insert($0.pid).inserted }
    }
}
