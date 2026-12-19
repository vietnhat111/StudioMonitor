import Combine
import Foundation
import StudioCore

/// Điều phối: nối service ↔ data ↔ ui. Chỉ dùng trên main thread.
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: MetricsSnapshot?
    @Published private(set) var history: [HistoryPoint] = []
    @Published var settings: AppSettings {
        didSet { applySettings(old: oldValue) }
    }
    let systemInfo: SystemInfo

    /// Phát sau khi snapshot và lịch sử đã cập nhật xong (khác `$snapshot` phát trước khi gán).
    let didUpdate = PassthroughSubject<Void, Never>()

    private var buffer = RingBuffer<HistoryPoint>(capacity: MonitorDefaults.historyCapacity)
    private var alerts = AlertEvaluator()
    private let service: SamplingService?
    private let store: SettingsStore?
    private let notifier = NotificationService()
    /// Những nơi đang hiển thị danh sách tiến trình (dashboard, popover CPU/RAM).
    private var processViewers = Set<String>()

    init() {
        let store = SettingsStore()
        let service = SamplingService()
        self.store = store
        self.service = service
        settings = store.load()
        systemInfo = SystemInfoReader.read()
        service.onSnapshot = { [weak self] in self?.handle($0) }
        service.start(interval: settings.sampleInterval)
        if settings.alertsEnabled { notifier.requestAuthorizationIfNeeded() }
    }

    /// Dùng để chụp ảnh giao diện: số liệu cố định, không chạy service, không lưu cài đặt.
    init(preview snapshot: MetricsSnapshot, history: [HistoryPoint], systemInfo: SystemInfo,
         settings: AppSettings = AppSettings()) {
        service = nil
        store = nil
        self.settings = settings
        self.systemInfo = systemInfo
        self.snapshot = snapshot
        self.history = history
    }

    deinit { service?.stop() }

    /// Chỉ quét tiến trình khi có nơi đang hiển thị, để tiết kiệm năng lượng.
    func setProcessViewer(_ id: String, active: Bool) {
        let changed = active ? processViewers.insert(id).inserted : processViewers.remove(id) != nil
        guard changed else { return }
        service?.setProcessTracking(enabled: !processViewers.isEmpty)
    }

    @discardableResult
    func terminate(_ process: ProcessUsage) -> Bool {
        ProcessSampler.terminate(pid: process.pid)
    }

    private func handle(_ s: MetricsSnapshot) {
        // Không còn nơi hiển thị thì bỏ danh sách tiến trình đến muộn.
        var s = s
        if processViewers.isEmpty { s.processes = [] }
        snapshot = s
        buffer.append(HistoryPoint(s))
        history = buffer.elements
        didUpdate.send()

        guard settings.alertsEnabled else { return }
        let fired = alerts.evaluate(s.alertInputs, thresholds: settings.thresholds, now: s.timestamp)
        if !fired.isEmpty { notifier.post(fired, snapshot: s) }
    }

    private func applySettings(old: AppSettings) {
        guard settings != old else { return }
        store?.save(settings)
        if settings.sampleInterval != old.sampleInterval { service?.setInterval(settings.sampleInterval) }
        if settings.alertsEnabled && !old.alertsEnabled { notifier.requestAuthorizationIfNeeded() }
        if settings.thresholds != old.thresholds || settings.alertsEnabled != old.alertsEnabled { alerts.reset() }
    }
}
