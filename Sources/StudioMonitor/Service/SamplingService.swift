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
                                             selfLines: self.selfReport(), chipLines: self.chip.diagnostics())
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
        if let mark = selfMark,
           let f = SelfUsage.fraction(cpuBefore: mark.cpu, cpuNow: cpu, wallBefore: mark.wall, wallNow: wall) {
            selfFractions.append(f)
        }
        if selfStart == nil { selfStart = (wall, redraws) }
        selfMark = (cpu, wall, redraws)
    }

    private func selfReport() -> [String] {
        guard let start = selfStart, let mark = selfMark else { return SelfUsage.report(fractions: [], menuBarRedraws: 0, seconds: 0) }
        return SelfUsage.report(fractions: selfFractions.elements, menuBarRedraws: mark.redraws - start.redraws,
                                seconds: mark.wall - start.wall)
    }

    private func schedule(interval: TimeInterval) {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: AppSettings.clampInterval(interval), leeway: Self.timerLeeway)
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        t.resume()
    }

    private func tick() {
        measureSelf()
        let time = SystemAPI.monotonicSeconds()
        let cpuResult = cpu.sample()
        let net = network.sample(time: time)
        let mem = memory.sample()
        let diskResult = disk.sample(time: time)
        let smcResult = smc.sample()
        var chipMetrics = includeChip ? chip.sample(time: time) : nil
        if (chipMetrics?.dramPower ?? 0) <= 0, let dram = smcResult.dram { chipMetrics?.dramPower = dram }
        let scan = shouldScanProcesses(time: time, cpu: cpuResult.load.total)
        let processList = scan ? processes.sample(limit: MonitorDefaults.topProcessCount) : []
        if scan { lastProcessScan = time }
        let gpuUsage = gpu.sample()?.measured(chipMetrics?.gpuActive)
        if let g = gpuUsage, let driver = g.driver { gpuPairs.append(.init(measured: g.device, driver: driver)) }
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
            temperatures: thermal.sample(cores: smc.coreTemperatures()),
            processes: processList,
            fans: smcResult.fans,
            systemPower: smcResult.power,
            cpuLoad: cpuResult.load,
            networkTotals: net.totals,
            networkInterface: net.interface,
            bluetooth: bluetooth.sample(time: time),
            loadAverage: SystemAPI.loadAverage(),
            diskTotals: diskResult.totals,
            powerRails: smcResult.rails,
            chip: chipMetrics,
            thermalPressure: pressure.sample(),
            ssd: ssd.sample(time: time),
            ports: ports.sample(time: time),
            swapOutBytes: mem.swapOut,
            processSeconds: scan ? processes.coveredSeconds : 0)
        lastSnapshot = snapshot
        DispatchQueue.main.async { [weak self] in self?.onSnapshot?(snapshot) }
    }
}
