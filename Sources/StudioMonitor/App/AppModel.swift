import Foundation
import StudioCore

/// Điều phối: nối service ↔ data ↔ ui. Chỉ dùng trên main thread.
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: MetricsSnapshot?
    @Published private(set) var history: [HistoryPoint] = []
    @Published var settings: AppSettings {
        didSet { applySettings(old: oldValue) }
    }

    private var buffer = RingBuffer<HistoryPoint>(capacity: MonitorDefaults.historyCapacity)
    private var alerts = AlertEvaluator()
    private let service = SamplingService()
    private let store = SettingsStore()
    private let notifier = NotificationService()
    private var dashboardCount = 0

    init() {
        settings = store.load()
        service.onSnapshot = { [weak self] in self?.handle($0) }
        service.start(interval: settings.sampleInterval)
        if settings.alertsEnabled { notifier.requestAuthorizationIfNeeded() }
    }

    deinit { service.stop() }

    /// Dashboard mở/đóng: chỉ quét tiến trình khi có người xem để tiết kiệm năng lượng.
    func dashboardDidAppear() {
        dashboardCount += 1
        updateProcessTracking()
    }

    func dashboardDidDisappear() {
        dashboardCount = max(0, dashboardCount - 1)
        updateProcessTracking()
    }

    @discardableResult
    func terminate(_ process: ProcessUsage) -> Bool {
        ProcessSampler.terminate(pid: process.pid)
    }

    private func updateProcessTracking() {
        service.setProcessTracking(enabled: dashboardCount > 0, sort: settings.sort)
    }

    private func handle(_ s: MetricsSnapshot) {
        // Dashboard đã đóng thì bỏ danh sách tiến trình đến muộn.
        var s = s
        if dashboardCount == 0 { s.processes = [] }
        snapshot = s
        buffer.append(HistoryPoint(s))
        history = buffer.elements

        guard settings.alertsEnabled else { return }
        let fired = alerts.evaluate(s.alertInputs, thresholds: settings.thresholds, now: s.timestamp)
        if !fired.isEmpty { notifier.post(fired, snapshot: s) }
    }

    private func applySettings(old: AppSettings) {
        guard settings != old else { return }
        store.save(settings)
        if settings.sampleInterval != old.sampleInterval { service.setInterval(settings.sampleInterval) }
        if settings.processSort != old.processSort { updateProcessTracking() }
        if settings.alertsEnabled && !old.alertsEnabled { notifier.requestAuthorizationIfNeeded() }
        if settings.thresholds != old.thresholds || settings.alertsEnabled != old.alertsEnabled { alerts.reset() }
    }
}
