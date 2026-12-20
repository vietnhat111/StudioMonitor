import Combine
import Foundation
import StudioCore

/// Ghi chú của bản vừa cài, hiện một lần sau khi cập nhật.
struct WhatsNew: Identifiable, Equatable {
    var id: String { version }
    let version: String
    let notes: String
}

/// Điều phối: nối service ↔ data ↔ ui. Chỉ dùng trên main thread.
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: MetricsSnapshot?
    /// Mẫu trực tiếp ~10 phút gần nhất (cho ô thanh menu và khoảng 10 phút).
    @Published private(set) var history: [HistoryPoint] = []
    /// Dữ liệu biểu đồ theo khoảng đang chọn; nil = không có số liệu (máy ngủ / app tắt).
    @Published private(set) var chart: [HistoryBucket?] = []
    @Published private(set) var updateState: UpdateState = .idle
    /// Ghi chú của bản vừa được cập nhật (hiện cửa sổ "Có gì mới" một lần).
    @Published var whatsNew: WhatsNew?
    @Published var settings: AppSettings {
        didSet { applySettings(old: oldValue) }
    }
    let systemInfo: SystemInfo

    /// Phát sau khi snapshot và lịch sử đã cập nhật xong (khác `$snapshot` phát trước khi gán).
    let didUpdate = PassthroughSubject<Void, Never>()

    private var buffer = RingBuffer<HistoryPoint>(capacity: MonitorDefaults.historyCapacity)
    private var aggregator = BucketAggregator()
    private var storedBuckets: [HistoryBucket] = []
    private var alerts = AlertEvaluator()
    private var batteryWatcher = LowBatteryWatcher()
    private let service: SamplingService?
    private let store: SettingsStore?
    private let historyStore: HistoryStore?
    private let updater: UpdateService?
    private let notifier = NotificationService()
    private let widget: WidgetBridge?
    private var widgetPublished = false
    /// Những nơi đang hiển thị danh sách tiến trình (dashboard, popover CPU/RAM).
    private var processViewers = Set<String>()

    var currentVersion: AppVersion? { updater?.currentVersion }

    init() {
        let store = SettingsStore()
        let service = SamplingService()
        let historyStore = HistoryStore()
        let updater = UpdateService()
        self.store = store
        self.service = service
        self.historyStore = historyStore
        self.updater = updater
        self.widget = WidgetBridge()
        settings = store.load()
        systemInfo = SystemInfoReader.read()

        service.onSnapshot = { [weak self] in self?.handle($0) }
        service.start(interval: settings.sampleInterval)
        historyStore.load { [weak self] buckets in
            guard let self else { return }
            self.storedBuckets = buckets + self.storedBuckets
            self.refreshChart()
        }
        updater.onStateChange = { [weak self] in self?.updateState = $0 }
        scheduleUpdates()
        if settings.alertsEnabled || settings.lowBatteryAlerts { notifier.requestAuthorizationIfNeeded() }
        showNotesIfJustUpdated()
    }

    /// Dùng để chụp ảnh giao diện: số liệu cố định, không chạy service, không lưu gì.
    init(preview snapshot: MetricsSnapshot, history: [HistoryPoint], buckets: [HistoryBucket],
         systemInfo: SystemInfo, settings: AppSettings = AppSettings()) {
        service = nil
        store = nil
        historyStore = nil
        updater = nil
        widget = nil
        self.settings = settings
        self.systemInfo = systemInfo
        self.snapshot = snapshot
        self.history = history
        self.storedBuckets = buckets
        refreshChart(now: snapshot.timestamp.timeIntervalSince1970)
    }

    deinit { service?.stop() }

    // MARK: Tiến trình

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

    // MARK: Cập nhật

    func checkForUpdates() {
        updater?.check(userInitiated: true, autoInstall: false)
    }

    func installUpdate() {
        if case .available(let release) = updateState { updater?.install(release) }
    }

    private func scheduleUpdates() {
        updater?.schedule(enabled: settings.autoCheckUpdates) { [weak self] in
            self?.settings.autoInstallUpdates ?? false
        }
    }

    private func showNotesIfJustUpdated() {
        let defaults = UserDefaults.standard
        guard let tag = defaults.string(forKey: UpdateService.justInstalledKey) else { return }
        let notes = defaults.string(forKey: UpdateService.justInstalledNotesKey) ?? ""
        defaults.removeObject(forKey: UpdateService.justInstalledKey)
        defaults.removeObject(forKey: UpdateService.justInstalledNotesKey)
        guard let installed = AppVersion.parseTag(tag), let current = currentVersion, installed == current else { return }
        whatsNew = WhatsNew(version: current.short, notes: notes)
        notifier.postUpdated(to: current.short)
    }

    // MARK: Số liệu

    private func handle(_ s: MetricsSnapshot) {
        // Không còn nơi hiển thị thì bỏ danh sách tiến trình đến muộn.
        var s = s
        if processViewers.isEmpty { s.processes = [] }
        snapshot = s
        let point = HistoryPoint(s)
        buffer.append(point)
        history = buffer.elements

        let minuteDone = aggregator.add(HistoryBucket(point))
        if let done = minuteDone {
            storedBuckets.append(done)
            historyStore?.append(done)
            if let first = storedBuckets.first, first.time < done.time - HistoryRetention.keep {
                storedBuckets = HistoryDownsampler.pruned(storedBuckets, now: done.time)
            }
        }
        if settings.range.usesLiveSamples || minuteDone != nil { refreshChart() }
        if minuteDone != nil || !widgetPublished { publishWidget(s) }
        didUpdate.send()

        if settings.alertsEnabled {
            let fired = alerts.evaluate(s.alertInputs, thresholds: settings.thresholds, now: s.timestamp)
            if !fired.isEmpty { notifier.post(fired, snapshot: s) }
        }
        if settings.lowBatteryAlerts {
            for low in batteryWatcher.evaluate(s.bluetooth, threshold: settings.lowBatteryPercent) {
                notifier.postLowBattery(low.device, percent: low.percent)
            }
        }
    }

    /// Mỗi phút ghi dữ liệu cho widget (kèm biểu đồ 1 giờ).
    private func publishWidget(_ s: MetricsSnapshot) {
        guard let widget else { return }
        widgetPublished = true
        var all = storedBuckets
        if let partial = aggregator.partial { all.append(partial) }
        let lastHour = HistoryDownsampler.slots(all, range: .hour, now: s.timestamp.timeIntervalSince1970)
        widget.publish(WidgetPayload.make(snapshot: s, lastHour: lastHour, info: systemInfo))
    }

    private func refreshChart(now: TimeInterval = Date().timeIntervalSince1970) {
        let range = settings.range
        if range.usesLiveSamples {
            chart = history.map { HistoryBucket($0) }
        } else {
            var all = storedBuckets
            if let partial = aggregator.partial { all.append(partial) }
            chart = HistoryDownsampler.slots(all, range: range, now: now)
        }
    }

    private func applySettings(old: AppSettings) {
        guard settings != old else { return }
        store?.save(settings)
        if settings.sampleInterval != old.sampleInterval { service?.setInterval(settings.sampleInterval) }
        if (settings.alertsEnabled && !old.alertsEnabled) || (settings.lowBatteryAlerts && !old.lowBatteryAlerts) {
            notifier.requestAuthorizationIfNeeded()
        }
        if settings.thresholds != old.thresholds || settings.alertsEnabled != old.alertsEnabled { alerts.reset() }
        if settings.historyRange != old.historyRange { refreshChart() }
        if settings.autoCheckUpdates != old.autoCheckUpdates { scheduleUpdates() }
    }
}
