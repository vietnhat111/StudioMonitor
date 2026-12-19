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
    private let network = NetworkSampler()
    private let disk = DiskSampler()
    private let thermal = ThermalSampler()
    private let processes = ProcessSampler()
    private let smc = SMCSampler()
    private var includeProcesses = false
    private var processSort: ProcessSort = .cpu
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

    func setProcessTracking(enabled: Bool, sort: ProcessSort) {
        queue.async { [weak self] in
            guard let self else { return }
            if enabled && !self.includeProcesses { self.processes.reset() }
            self.includeProcesses = enabled
            self.processSort = sort
        }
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
        let time = SystemAPI.monotonicSeconds()
        let cpuResult = cpu.sample()
        let mem = memory.sample()
        let diskResult = disk.sample(time: time)
        let smcResult = smc.sample()
        let snapshot = MetricsSnapshot(
            timestamp: Date(),
            cpuTotal: cpuResult.total,
            cores: cpuResult.cores,
            memory: mem.usage,
            swapUsed: mem.swapUsed,
            memoryFreePercent: mem.freePercent,
            gpu: gpu.sample(),
            network: network.sample(time: time),
            disk: diskResult.rates,
            diskSpace: diskResult.space,
            temperatures: thermal.sample(),
            processes: includeProcesses
                ? processes.sample(sort: processSort, limit: MonitorDefaults.topProcessCount)
                : [],
            fans: smcResult.fans,
            systemPower: smcResult.power)
        DispatchQueue.main.async { [weak self] in self?.onSnapshot?(snapshot) }
    }
}
