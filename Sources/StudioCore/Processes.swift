public struct ProcessUsage: Identifiable, Equatable, Sendable {
    public var id: Int32 { pid }
    public let pid: Int32
    public var name: String
    /// 100 = một nhân chạy hết công suất (giống Activity Monitor).
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    /// Byte đọc + ghi ổ đĩa mỗi giây.
    public let diskBytesPerSecond: Double
    /// Watt phần CPU của tiến trình (không gồm GPU); 0 nếu không đọc được.
    public let watts: Double
    /// % thời gian GPU (100 = GPU chạy riêng cho tiến trình này suốt).
    public var gpuPercent: Double
    /// Tiến trình của hệ thống: chỉ xem, không tắt được.
    public var isSystem = false
    /// Đường dẫn app chứa tiến trình ("/Applications/Xcode.app"); nil nếu không thuộc app nào.
    public var appPath: String?
    /// Tên app để gộp các tiến trình con lại với nhau.
    public var app: String { AppIdentity.name(bundlePath: appPath, process: name) }

    public init(pid: Int32, name: String, cpuPercent: Double, memoryBytes: UInt64, diskBytesPerSecond: Double = 0,
                watts: Double = 0, appPath: String? = nil, gpuPercent: Double = 0) {
        self.pid = pid; self.name = name; self.cpuPercent = cpuPercent; self.memoryBytes = memoryBytes
        self.diskBytesPerSecond = diskBytesPerSecond; self.watts = watts
        self.appPath = appPath; self.gpuPercent = gpuPercent
    }
}

public enum ProcessEnergy {
    /// Watt giữa hai lần đọc năng lượng cộng dồn (nano Jun / nano giây = Watt).
    public static func watts(previous: UInt64, current: UInt64, elapsedNanos: UInt64) -> Double {
        guard elapsedNanos > 0, current >= previous else { return 0 }
        return Double(current - previous) / Double(elapsedNanos)
    }
}

public enum ProcessDisk {
    /// Byte/giây giữa hai lần đọc tổng byte đọc+ghi của tiến trình.
    public static func rate(previous: UInt64, current: UInt64, elapsedNanos: UInt64) -> Double {
        guard elapsedNanos > 0, current >= previous else { return 0 }
        return Double(current - previous) / (Double(elapsedNanos) / 1e9)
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
    case cpu, gpu, memory, disk, power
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
            case .gpu:
                if a.gpuPercent != b.gpuPercent { return a.gpuPercent > b.gpuPercent }
                if a.cpuPercent != b.cpuPercent { return a.cpuPercent > b.cpuPercent }
            case .memory:
                if a.memoryBytes != b.memoryBytes { return a.memoryBytes > b.memoryBytes }
                if a.cpuPercent != b.cpuPercent { return a.cpuPercent > b.cpuPercent }
            case .disk:
                if a.diskBytesPerSecond != b.diskBytesPerSecond { return a.diskBytesPerSecond > b.diskBytesPerSecond }
                if a.cpuPercent != b.cpuPercent { return a.cpuPercent > b.cpuPercent }
            case .power:
                if a.watts != b.watts { return a.watts > b.watts }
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
        return ProcessSort.allCases.flatMap { rank(items, by: $0, limit: limit) }
            .filter { seen.insert($0.pid).inserted }
    }
}
