import Foundation
import IOKit
import StudioCore

/// % GPU theo tiến trình. Driver ghi thời gian GPU của mỗi kết nối vào thuộc tính "AppUsage" trong IORegistry
/// (cách đọc tham khảo Stats, MIT). Chỉ dùng trên hàng đợi lấy mẫu.
final class ProcessGPUSampler {
    private var previous: [UInt64: ProcessGPU.Client] = [:]

    func reset() { previous = [:] }

    func sample(elapsedNanos: UInt64) -> [pid_t: Double] {
        let current = readClients()
        defer { previous = current }
        return ProcessGPU.percent(previous: previous, current: current, elapsedNanos: elapsedNanos)
    }

    private func readClients() -> [UInt64: ProcessGPU.Client] {
        var out: [UInt64: ProcessGPU.Client] = [:]
        SystemAPI.forEachService(matching: "IOAccelerator") { accelerator in
            var children: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(accelerator, kIOServicePlane, &children) == KERN_SUCCESS else { return }
            defer { IOObjectRelease(children) }
            while case let child = IOIteratorNext(children), child != 0 {
                defer { IOObjectRelease(child) }
                var id: UInt64 = 0
                guard IORegistryEntryGetRegistryEntryID(child, &id) == KERN_SUCCESS,
                      let creator = Self.property(child, "IOUserClientCreator") as? String,
                      let pid = ProcessGPU.pid(creator: creator),
                      let queues = Self.property(child, "AppUsage") as? [[String: Any]] else { continue }
                let nanos = queues.reduce(UInt64(0)) { $0 &+ (($1["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0) }
                out[id] = ProcessGPU.Client(pid: pid, nanos: nanos)
            }
        }
        return out
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}

/// CPU và bộ nhớ của tiến trình hệ thống qua `/bin/ps` (Apple cho phép ps đọc mọi tiến trình).
/// Chạy lệnh ngoài tốn hơn gọi API nên đọc thưa và giữ kết quả giữa hai lần. Chỉ dùng trên hàng đợi lấy mẫu.
final class SystemProcessSampler {
    private static let interval: TimeInterval = 6
    private var previous: [pid_t: Double] = [:]
    private var lastRead: TimeInterval = 0
    private var latest: [ProcessUsage] = []

    func reset() {
        previous = [:]
        lastRead = 0
        latest = []
    }

    /// `known`: các pid đã đọc được bằng API thường, không cần lấy ở đây.
    func sample(time: TimeInterval, known: Set<pid_t>) -> [ProcessUsage] {
        if lastRead == 0 || time - lastRead >= Self.interval { read(time: time) }
        return latest.filter { !known.contains($0.pid) }
    }

    private func read(time: TimeInterval) {
        let rows = SystemProcesses.parse(Self.runPS())
        let elapsed = lastRead == 0 ? 0 : time - lastRead
        latest = rows.map { row in
            let used = previous[row.pid].map { max(0, row.cpuSeconds - $0) } ?? 0
            var p = ProcessUsage(pid: row.pid, name: row.name, cpuPercent: elapsed > 0 ? used / elapsed * 100 : 0,
                                 memoryBytes: row.memoryBytes, appPath: AppIdentity.bundlePath(executable: row.path))
            p.isSystem = true
            return p
        }
        previous = Dictionary(rows.map { ($0.pid, $0.cpuSeconds) }, uniquingKeysWith: { a, _ in a })
        lastRead = time
    }

    private static func runPS() -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = SystemProcesses.arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
