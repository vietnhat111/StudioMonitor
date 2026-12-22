import Foundation

/// Chạy `system_profiler <loại> -json` (chậm, 1–2 giây) thưa thớt trên hàng đợi riêng và nhớ kết quả gần nhất.
/// Dùng chung cho Bluetooth và Thunderbolt.
final class ProfilerFeed<Value> {
    private static var timeout: TimeInterval { 20 }

    private let dataType: String
    private let every: TimeInterval
    private let parse: (Data) -> Value?
    private let queue: DispatchQueue
    private let lock = NSLock()
    // --- bảo vệ bằng lock ---
    private var value: Value?
    private var running = false
    private var lastRun: TimeInterval?
    // ------------------------

    init(dataType: String, every: TimeInterval, parse: @escaping (Data) -> Value?) {
        self.dataType = dataType
        self.every = every
        self.parse = parse
        queue = DispatchQueue(label: "studio.monitor.profiler.\(dataType)", qos: .background)
    }

    /// Trả kết quả gần nhất ngay; tới hạn thì chạy lại ở nền.
    func latest(time: TimeInterval) -> Value? {
        lock.lock()
        let due = !running && (lastRun.map { time - $0 >= every } ?? true)
        if due { running = true; lastRun = time }
        let current = value
        lock.unlock()
        if due { start() }
        return current
    }

    /// Lần gọi `latest` kế tiếp sẽ đọc lại.
    func invalidate() {
        lock.lock()
        lastRun = nil
        lock.unlock()
    }

    private func start() {
        queue.async { [weak self] in
            guard let self else { return }
            let fresh = Self.run(self.dataType).flatMap(self.parse)
            self.lock.lock()
            if let fresh { self.value = fresh } // lỗi thì giữ kết quả cũ
            self.running = false
            self.lock.unlock()
        }
    }

    static func run(_ dataType: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = [dataType, "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timer.cancel()
        return process.terminationStatus == 0 ? data : nil
    }
}
