import Foundation
import StudioCore

/// Chạy vòng lấy mẫu trên một hàng đợi nền riêng.
/// Mọi sampler và trạng thái bên dưới chỉ được chạm trên `queue` (thread-confined).
/// Kết quả được đẩy về main thread qua `onSnapshot`.
final class SamplingService {
    private let queue = DispatchQueue(label: "studio.monitor.sampling", qos: .utility)
    private var timer: DispatchSourceTimer?

    // --- chỉ dùng trên queue ---
    private let cpu = CPUSampler()
    private let memory = MemorySampler()
    private let gpu = GPUSampler()
    /// Khoảng 10 phút gần nhất, cho báo cáo phần cứng.
    /// CPU của chính app, khoảng 10 phút gần nhất.
    private var selfFractions = RingBuffer<Double>(capacity: MonitorDefaults.historyCapacity)
    private var selfMark: (cpu: TimeInterval, wall: TimeInterval, redraws: Int)?
    private var selfStart: (wall: TimeInterval, redraws: Int)?
    private var profile = TickProfile()
    private var lastTemperatures: (time: TimeInterval, summary: TemperatureSummary)?
    /// Luồng chính, để tách CPU của giao diện khỏi CPU của phần đo.
    private let mainThread: mach_port_t = Thread.isMainThread ? mach_thread_self() : DispatchQueue.main.sync { mach_thread_self() }
    private var mainMark: TimeInterval?
    private var mainFractions = RingBuffer<Double>(capacity: MonitorDefaults.historyCapacity)
    private var lastCapture: TimeInterval?
    /// Máy build hạ ngưỡng để thử việc tự chụp.
    private let captureThreshold = ProcessInfo.processInfo.environment["STUDIO_CAPTURE_FRACTION"].flatMap(Double.init)
        ?? SelfWatch.captureFraction
    private var gpuPairs = RingBuffer<GPUComparison.Pair>(capacity: MonitorDefaults.historyCapacity)
    private let network = NetworkSampler()
    private let disk = DiskSampler()
    private let thermal = ThermalSampler()
    private let processes = ProcessSampler()
    private let smc = SMCSampler()
    private let bluetooth = BluetoothSampler()
    private let chip = IOReportSampler()
    private let pressure = ThermalPressureSampler()
    private let ssd = SSDHealthSampler()
    private let ports = PortsSampler()
    private var lastSnapshot: MetricsSnapshot?
    private var includeProcesses = false
    private var journalProcesses = false
    private var lastProcessScan: TimeInterval = 0
    private var includeChip = true
    // ---------------------------

    /// Gọi trên main thread. Đặt trước khi `start`.
    var onSnapshot: ((MetricsSnapshot) -> Void)?
    /// App tự thấy mình dùng CPU cao kéo dài (phần của một lõi). Gọi trên main thread.
    var onSelfHeavy: ((Double) -> Void)?

    private static let timerLeeway = DispatchTimeInterval.milliseconds(250)

    func start(interval: TimeInterval) {
        queue.async { [weak self] in self?.schedule(interval: interval) }
    }

    func stop() {
        queue.async { [weak self] in
            self?.timer?.cancel()
            self?.timer = nil
        }
    }

    func setInterval(_ interval: TimeInterval) {
        queue.async { [weak self] in self?.schedule(interval: interval) }
    }

    func setProcessTracking(enabled: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            if enabled && !self.includeProcesses && !self.journalProcesses { self.processes.reset() }
            self.includeProcesses = enabled
        }
    }

    /// Quét tiến trình thưa ở chế độ nền cho nhật ký và cảnh báo app chạy ngầm.
    func setBackgroundProcessScan(enabled: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            if enabled && !self.includeProcesses && !self.journalProcesses { self.processes.reset() }
            self.journalProcesses = enabled
        }
    }

    /// Chỉ gọi trên `queue`.
    private func shouldScanProcesses(time: TimeInterval, cpu: Double) -> Bool {
        if includeProcesses { return true }
        return journalProcesses && (cpu >= MonitorDefaults.journalBusyFraction
            || time - lastProcessScan >= MonitorDefaults.journalProcessInterval)
    }

    func setChipMetrics(enabled: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            if !enabled { self.chip.reset() }
            self.includeChip = enabled
        }
    }

    func refreshPorts() {
        queue.async { [weak self] in self?.ports.refresh() }
    }

    /// Báo cáo số liệu thô của phần cứng; `completion` gọi trên main thread.
    func diagnostics(_ completion: @escaping (String) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            let text = DiagnosticsReport.make(snapshot: self.lastSnapshot, gpuPairs: self.gpuPairs.elements,
                                             selfLines: self.selfReport() + self.profile.report() + Self.captureLines(), chipLines: self.chip.diagnostics())
            DispatchQueue.main.async { completion(text) }
        }
    }

    /// Chỉ gọi trên `queue`.
    private func measureSelf() {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return }
        func seconds(_ t: timeval) -> TimeInterval { TimeInterval(t.tv_sec) + TimeInterval(t.tv_usec) / 1_000_000 }
        let cpu = seconds(usage.ru_utime) + seconds(usage.ru_stime)
        let wall = SystemAPI.monotonicSeconds()
        let redraws = EventCounter.menuBarRedraws.value
        let main = Self.cpuSeconds(thread: mainThread)
        if let mark = selfMark,
           let f = SelfUsage.fraction(cpuBefore: mark.cpu, cpuNow: cpu, wallBefore: mark.wall, wallNow: wall) {
            selfFractions.append(f)
            if let before = mainMark, let main,
               let m = SelfUsage.fraction(cpuBefore: before, cpuNow: main, wallBefore: mark.wall, wallNow: wall) {
                mainFractions.append(m)
            }
            if SelfWatch.shouldCapture(recent: selfFractions.elements, now: wall, lastCapture: lastCapture,
                                       threshold: captureThreshold) {
                lastCapture = wall
                Self.capture()
                let recent = selfFractions.elements.suffix(SelfWatch.window)
                let mean = recent.reduce(0, +) / Double(recent.count)
                // Ngưỡng hạ thấp là lúc máy build thử việc tự chụp: không báo người dùng.
                if mean >= SelfWatch.captureFraction {
                    DispatchQueue.main.async { [weak self] in self?.onSelfHeavy?(mean) }
                }
            }
        }
        mainMark = main
        if selfStart == nil { selfStart = (wall, redraws) }
        selfMark = (cpu, wall, redraws)
    }

    private func selfReport() -> [String] {
        guard let start = selfStart, let mark = selfMark else { return SelfUsage.report(fractions: [], menuBarRedraws: 0, seconds: 0) }
        var lines = SelfUsage.report(fractions: selfFractions.elements, menuBarRedraws: mark.redraws - start.redraws,
                                     seconds: mark.wall - start.wall)
        let main = mainFractions.elements
        if let peak = main.max() {
            lines.append(String(format: "  riêng luồng chính (giao diện): trung bình %.1f%%, cao nhất %.1f%%",
                                main.reduce(0, +) / Double(main.count) * 100, peak * 100))
        }
        return lines
    }

    private static func cpuSeconds(thread: mach_port_t) -> TimeInterval? {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        func seconds(_ t: time_value_t) -> TimeInterval { TimeInterval(t.seconds) + TimeInterval(t.microseconds) / 1_000_000 }
        return seconds(info.user_time) + seconds(info.system_time)
    }

    // MARK: Tự chụp khi dùng CPU cao

    private static var captureURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StudioMonitor", isDirectory: true).appendingPathComponent(SelfWatch.fileName)
    }

    /// Chạy lệnh `sample` của macOS lên chính app để biết hàm nào đang chạy; kết quả chỉ lưu trên máy.
    private static func capture() {
        let url = captureURL
        let pid = ProcessInfo.processInfo.processIdentifier
        DispatchQueue.global(qos: .background).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
            task.arguments = ["\(pid)", "\(SelfWatch.sampleSeconds)", "-file", url.path]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? task.run()
            task.waitUntilExit()
        }
    }

    private static func captureLines() -> [String] {
        guard let text = try? String(contentsOf: captureURL, encoding: .utf8) else {
            return ["[Tự chụp khi CPU cao] chưa lần nào"]
        }
        let date = (try? FileManager.default.attributesOfItem(atPath: captureURL.path)[.modificationDate]) as? Date
        return ["[Tự chụp khi CPU cao] lần gần nhất: \(date.map { ISO8601DateFormatter().string(from: $0) } ?? "không rõ")"]
            + SelfWatch.digest(text)
    }

    private func schedule(interval: TimeInterval) {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: AppSettings.clampInterval(interval), leeway: Self.timerLeeway)
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        t.resume()
    }

    /// Đo thời gian một việc trong vòng lấy mẫu.
    private func timed<T>(_ name: String, _ work: () -> T) -> T {
        let start = SystemAPI.monotonicSeconds()
        defer { profile.add(name, SystemAPI.monotonicSeconds() - start) }
        return work()
    }

    /// Cảm biến nhiệt đổi chậm mà đọc tốn (hàng trăm lời gọi xuống driver): khi không ai mở cửa sổ thì đọc thưa.
    private func temperatures(time: TimeInterval) -> TemperatureSummary {
        if !includeProcesses, let last = lastTemperatures, time - last.time < MonitorDefaults.idleSensorInterval {
            return last.summary
        }
        let summary = timed("nhiệt độ") { thermal.sample(cores: smc.coreTemperatures()) }
        lastTemperatures = (time, summary)
        return summary
    }

    private func tick() {
        measureSelf()
        let time = SystemAPI.monotonicSeconds()
        let cpuResult = timed("cpu") { cpu.sample() }
        let net = timed("mạng") { network.sample(time: time) }
        let mem = timed("bộ nhớ") { memory.sample() }
        let diskResult = timed("ổ đĩa") { disk.sample(time: time) }
        let smcResult = timed("smc") { smc.sample() }
        var chipMetrics = includeChip ? timed("chip") { chip.sample(time: time) } : nil
        if (chipMetrics?.dramPower ?? 0) <= 0, let dram = smcResult.dram { chipMetrics?.dramPower = dram }
        let scan = shouldScanProcesses(time: time, cpu: cpuResult.load.total)
        let processList = scan ? timed("tiến trình") { processes.sample(limit: MonitorDefaults.topProcessCount) } : []
        if scan { lastProcessScan = time }
        let gpuUsage = timed("gpu") { gpu.sample()?.measured(chipMetrics?.gpuActive) }
        if let g = gpuUsage, let driver = g.driver { gpuPairs.append(.init(measured: g.device, driver: driver)) }
        let temperatureSummary = temperatures(time: time)
        let bluetoothDevices = timed("bluetooth") { bluetooth.sample(time: time) }
        let ssdHealth = timed("ssd") { ssd.sample(time: time) }
        let portList = timed("cổng") { ports.sample(time: time) }
        let snapshot = MetricsSnapshot(
            timestamp: Date(),
            cpuTotal: cpuResult.load.total,
            cores: cpuResult.cores,
            memory: mem.usage,
            swapUsed: mem.swapUsed,
            memoryFreePercent: mem.freePercent,
            gpu: gpuUsage,
            network: net.rates,
            disk: diskResult.rates,
            diskSpace: diskResult.space,
            temperatures: temperatureSummary,
            processes: processList,
            fans: smcResult.fans,
            systemPower: smcResult.power,
            cpuLoad: cpuResult.load,
            networkTotals: net.totals,
            networkInterface: net.interface,
            bluetooth: bluetoothDevices,
            loadAverage: SystemAPI.loadAverage(),
            diskTotals: diskResult.totals,
            powerRails: smcResult.rails,
            chip: chipMetrics,
            thermalPressure: pressure.sample(),
            ssd: ssdHealth,
            ports: portList,
            swapOutBytes: mem.swapOut,
            processSeconds: scan ? processes.coveredSeconds : 0)
        lastSnapshot = snapshot
        profile.endTick()
        DispatchQueue.main.async { [weak self] in
            let start = SystemAPI.monotonicSeconds()
            self?.onSnapshot?(snapshot)
            let spent = SystemAPI.monotonicSeconds() - start
            self?.queue.async { self?.profile.add("luồng chính xử lý", spent) }
        }
    }
}
