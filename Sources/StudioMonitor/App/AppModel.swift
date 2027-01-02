import Combine
import Foundation
import StudioCore

/// Ghi chú của bản vừa cài, hiện một lần sau khi cập nhật.
struct WhatsNew: Identifiable, Equatable {
    var id: String { version }
    let version: String
    let notes: String
}

/// Mọi thứ trang Mạng cần ngoài tốc độ: độ trễ, các lần mất mạng, chi tiết kết nối.
struct NetworkHealth: Equatable {
    /// Các lần đo gần nhất, cũ → mới.
    var probes: [NetworkProbe] = []
    var ongoing: NetworkOutage?
    /// Các lần mất mạng trong 7 ngày, mới nhất trước.
    var outages: [NetworkOutage] = []
    var details: NetworkDetails?
}

/// Điều phối: nối service ↔ data ↔ ui. Chỉ dùng trên main thread.
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: MetricsSnapshot?
    /// Mẫu trực tiếp ~10 phút gần nhất (cho ô thanh menu và khoảng 10 phút).
    @Published private(set) var history: [HistoryPoint] = []
    /// Dữ liệu biểu đồ theo khoảng đang chọn; nil = không có số liệu (máy ngủ / app tắt).
    @Published private(set) var chart: [HistoryBucket?] = []
    /// Thời điểm tương ứng từng ô của `chart` (hiện khi rê chuột).
    @Published private(set) var chartTimes: [Date] = []
    @Published private(set) var updateState: UpdateState = .idle
    /// Ghi chú của bản vừa được cập nhật (hiện cửa sổ "Có gì mới" một lần).
    @Published var whatsNew: WhatsNew?
    @Published private(set) var insights: [Insight] = []
    @Published private(set) var internet: InternetStatus = .unknown
    @Published private(set) var network = NetworkHealth()
    @Published private(set) var publicIP: PublicIPState = .hidden
    @Published var settings: AppSettings {
        didSet { applySettings(old: oldValue) }
    }
    /// Các đợt giảm tốc vì nhiệt và lượng ghi SSD mỗi ngày, tính lại mỗi phút từ lịch sử.
    @Published private(set) var throttleReport = ThrottleReport.empty
    @Published private(set) var dailyWrites: Double?
    @Published private(set) var diagnosticsMessage: String?
    /// App tự thấy mình dùng CPU cao (phần của một lõi); xoá khi đã lưu báo cáo.
    @Published private(set) var selfWarning: Double?
    /// Mở Cài đặt → Chung (bấm vào thông báo).
    var onOpenDiagnostics: (() -> Void)?
    /// Các đợt máy bận trong 7 ngày, mới nhất trước; `ongoingSpike` là đợt đang diễn ra.
    @Published private(set) var spikes: [SpikeEpisode] = []
    @Published private(set) var ongoingSpike: SpikeEpisode?
    /// App chạy ngầm tốn CPU: đang diễn ra, và đã qua trong 7 ngày (mới nhất trước).
    @Published private(set) var activeRunaways: [RunawayApp] = []
    @Published private(set) var pastRunaways: [RunawayApp] = []
    /// Mở trang Nhật ký (bấm vào thông báo).
    var onOpenJournal: (() -> Void)?
    @Published private(set) var appUsage: [AppUsagePeriod: [AppUsageTotal]] = [:]
    @Published private(set) var aiEngines: [AIEngine: AIEngineState] = [:]
    /// Các lần đo tốc độ AI, mới nhất trước.
    @Published private(set) var aiResults: [AISpeedResult] = []
    /// id của model đang đo; nil = không đo.
    @Published private(set) var aiMeasuring: String?
    @Published private(set) var aiMessage: String?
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
    private let historyStore: RecordStore<HistoryBucket>?
    private var spikeStore: RecordStore<SpikeEpisode>?
    private var usageStore: RecordStore<AppUsageSlice>?
    private var aiStore: RecordStore<AISpeedResult>?
    private var runawayStore: RecordStore<RunawayApp>?
    private var runawayDetector = RunawayDetector()
    private var spikeDetector = SpikeDetector()
    private var usageRecorder = AppUsageRecorder()
    private var usageSlices: [AppUsageSlice] = []
    private let localAI = LocalAIService()
    private static let appUsageLimit = 10
    private static let aiResultLimit = 20
    private static let aiKeep: TimeInterval = 90 * 86_400
    private let updater: UpdateService?
    private let notifier = NotificationService()
    private let widget: WidgetBridge?
    private let connectivity: ConnectivityService?
    private let probes: NetworkProbeService?
    private var outageDetector = OutageDetector()
    private var outageStore: RecordStore<NetworkOutage>?
    private var widgetPublished = false
    /// Những nơi đang hiển thị danh sách tiến trình (dashboard, popover CPU/RAM).
    private var processViewers = Set<String>()

    var currentVersion: AppVersion? { updater?.currentVersion }

    init() {
        let store = SettingsStore()
        let service = SamplingService()
        // Mỗi phút một dòng → ghi gọn lại khoảng nửa ngày một lần.
        let historyStore = RecordStore<HistoryBucket>(fileName: "history.jsonl", compactEvery: 720)
        let updater = UpdateService()
        self.store = store
        self.service = service
        self.historyStore = historyStore
        self.updater = updater
        self.widget = WidgetBridge()
        let connectivity = ConnectivityService()
        self.connectivity = connectivity
        let probes = NetworkProbeService(isLinkUp: { [weak connectivity] in connectivity?.isLinkUp ?? true })
        self.probes = probes
        settings = store.load()
        systemInfo = SystemInfoReader.read()

        service.onSnapshot = { [weak self] in self?.handle($0) }
        service.onSelfHeavy = { [weak self] fraction in
            self?.selfWarning = fraction
            self?.notifier.postSelfHeavy(fraction)
        }
        notifier.onOpenDiagnostics = { [weak self] in self?.onOpenDiagnostics?() }
        service.setChipMetrics(enabled: settings.chipMetrics)
        service.start(interval: settings.sampleInterval)
        historyStore.load { [weak self] buckets in
            guard let self else { return }
            self.storedBuckets = buckets + self.storedBuckets
            self.refreshChart()
            self.refreshInsights()
        }
        loadJournal()
        service.setBackgroundProcessScan(enabled: needsProcessScan(settings))
        notifier.registerActions()
        notifier.onRunawayAction = { [weak self] in self?.handle($0) }
        localAI.onState = { [weak self] in self?.aiEngines[$0] = $1 }
        connectivity.onStatus = { [weak self] in self?.internet = $0 }
        connectivity.start()
        probes.onProbe = { [weak self] in self?.handle($0) }
        probes.onDetails = { [weak self] in
            guard let self, self.network.details != $0 else { return }
            self.network.details = $0
        }
        probes.setEnabled(settings.networkCheck)
        updater.onStateChange = { [weak self] in self?.updateState = $0 }
        scheduleUpdates()
        if settings.alertsEnabled || settings.lowBatteryAlerts || settings.runawayAlerts { notifier.requestAuthorizationIfNeeded() }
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
        connectivity = nil
        probes = nil
        self.settings = settings
        self.systemInfo = systemInfo
        self.snapshot = snapshot
        self.history = history
        self.storedBuckets = buckets
        refreshChart(now: snapshot.timestamp.timeIntervalSince1970)
        updateDerived(now: snapshot.timestamp)
        internet = .online("Ethernet")
        publicIP = .value("113.161.24.87")
        // Trang AI ở chế độ xem thử vẫn hỏi máy chủ thật trên localhost (máy build chạy máy chủ giả để kiểm).
        localAI.onState = { [weak self] in self?.aiEngines[$0] = $1 }
    }

    /// Nhật ký mẫu để chụp ảnh giao diện.
    func setPreviewJournal(spikes: [SpikeEpisode], usage: [AppUsagePeriod: [AppUsageTotal]],
                           ai: [AIEngine: AIEngineState], results: [AISpeedResult],
                           runaways: (active: [RunawayApp], past: [RunawayApp]), network: NetworkHealth) {
        self.network = network
        self.spikes = spikes; appUsage = usage; aiEngines = ai; aiResults = results
        activeRunaways = runaways.active; pastRunaways = runaways.past
    }

    deinit {
        service?.stop()
        connectivity?.stop()
        probes?.stop()
    }

    // MARK: Mạng

    func fetchPublicIP() {
        guard let connectivity, publicIP != .loading else { return }
        publicIP = .loading
        connectivity.fetchPublicIP { [weak self] in self?.publicIP = $0 }
    }

    /// Trang Mạng gọi vài giây một lần khi đang hiện, để đo dày hơn và đọc chi tiết kết nối.
    func renewNetworkViewer() { probes?.renewViewer() }

    private func handle(_ probe: NetworkProbe) {
        guard settings.networkCheck else { return }
        network.probes = Array((network.probes + [probe]).suffix(ConnectionRules.recentProbes))
        if let done = outageDetector.add(probe) { save(done) }
        if network.ongoing != outageDetector.ongoing { network.ongoing = outageDetector.ongoing }
    }

    private func save(_ outage: NetworkOutage, beforeQuit: Bool = false) {
        network.outages.insert(outage, at: 0)
        if beforeQuit { outageStore?.appendNow(outage) } else { outageStore?.append(outage) }
    }

    private func closeOutage(beforeQuit: Bool = false) {
        if let done = outageDetector.close() { save(done, beforeQuit: beforeQuit) }
        network.ongoing = nil
    }

    // MARK: Xuất dữ liệu

    /// Toàn bộ lịch sử theo phút (7 ngày) dạng CSV.
    func historyCSV() -> String {
        var all = storedBuckets
        if let partial = aggregator.partial { all.append(partial) }
        return HistoryCSV.make(all)
    }

    // MARK: Nhật ký

    private func loadJournal() {
        let spikes = RecordStore<SpikeEpisode>(fileName: "spikes.jsonl", compactEvery: 200)
        let usage = RecordStore<AppUsageSlice>(fileName: "app-usage.jsonl", compactEvery: 144)
        let ai = RecordStore<AISpeedResult>(fileName: "ai-speed.jsonl", keep: Self.aiKeep, compactEvery: 100)
        let runaways = RecordStore<RunawayApp>(fileName: "runaways.jsonl", compactEvery: 100)
        let outages = RecordStore<NetworkOutage>(fileName: "outages.jsonl", compactEvery: 100)
        outageStore = outages
        outages.load { [weak self] loaded in self?.network.outages.append(contentsOf: loaded.reversed()) }
        runawayStore = runaways
        runaways.load { [weak self] loaded in self?.pastRunaways.append(contentsOf: loaded.reversed()) }
        spikeStore = spikes; usageStore = usage; aiStore = ai
        spikes.load { [weak self] loaded in self?.spikes.append(contentsOf: loaded.reversed()) }
        usage.load { [weak self] loaded in
            guard let self else { return }
            self.usageSlices = loaded + self.usageSlices
            self.refreshAppUsage()
        }
        ai.load { [weak self] loaded in
            guard let self else { return }
            self.aiResults = Array((self.aiResults + loaded.reversed()).prefix(Self.aiResultLimit))
        }
    }

    private func recordJournal(_ s: MetricsSnapshot) {
        guard settings.journalEnabled else { return }
        if let done = spikeDetector.add(s) { finish(done) }
        let current = spikeDetector.ongoing
        if current != ongoingSpike { ongoingSpike = current }
        let time = s.timestamp.timeIntervalSince1970
        if let slice = usageRecorder.add(s.processes, seconds: s.processSeconds, at: time) {
            usageSlices.append(slice)
            usageStore?.append(slice)
        }
    }

    // MARK: App chạy ngầm tốn CPU

    /// Máy build đặt biến này để khỏi chờ 30 phút khi thử.
    private static let runawayLimitOverride = ProcessInfo.processInfo.environment["STUDIO_RUNAWAY_SECONDS"].flatMap(Double.init)

    private func needsProcessScan(_ s: AppSettings) -> Bool { s.journalEnabled || s.runawayAlerts }

    private func watchRunaways(_ s: MetricsSnapshot) {
        guard settings.runawayAlerts, s.processSeconds > 0 else { return }
        let update = runawayDetector.add(
            s.processes, seconds: s.processSeconds, at: s.timestamp.timeIntervalSince1970,
            frontmost: AppControl.frontmostName, ignored: Set(settings.runawayIgnored),
            limit: Self.runawayLimitOverride ?? TimeInterval(settings.runawayMinutes * 60))
        update.finished.forEach { save($0) }
        update.toNotify.forEach(notifier.postRunaway)
        let changed = Set(runawayDetector.active.map(\.id)) != Set(activeRunaways.map(\.id))
        if runawayDetector.active != activeRunaways { activeRunaways = runawayDetector.active }
        if changed { refreshInsights() }
    }

    private func save(_ app: RunawayApp, beforeQuit: Bool = false) {
        pastRunaways.insert(app, at: 0)
        if beforeQuit { runawayStore?.appendNow(app) } else { runawayStore?.append(app) }
    }

    private func closeRunaways(beforeQuit: Bool = false) {
        runawayDetector.closeAll().forEach { save($0, beforeQuit: beforeQuit) }
        activeRunaways = []
    }

    private func handle(_ action: NotificationService.RunawayAction) {
        switch action {
        case .open: onOpenJournal?()
        case .quit(let path): AppControl.quit(path: path)
        case .ignore(let name): ignoreRunaway(name)
        }
    }

    func ignoreRunaway(_ name: String) {
        if !settings.runawayIgnored.contains(name) { settings.runawayIgnored.append(name) }
        activeRunaways.removeAll { $0.name == name }
    }

    func quitRunaway(_ app: RunawayApp) {
        if app.canQuit, let path = app.path { AppControl.quit(path: path) }
    }

    private func finish(_ episode: SpikeEpisode) {
        spikes.insert(episode, at: 0)
        spikeStore?.append(episode)
    }

    private func refreshAppUsage(now: Date = Date()) {
        let all = usageSlices + [usageRecorder.partial].compactMap { $0 }
        for period in AppUsagePeriod.allCases {
            appUsage[period] = AppUsageTotal.rank(all, since: period.start(now: now), limit: Self.appUsageLimit)
        }
    }

    /// Mỗi phút: bỏ dữ liệu quá 7 ngày và tính lại bảng xếp hạng.
    private func refreshJournal() {
        let now = Date().timeIntervalSince1970
        let keptSpikes = RecordLines.pruned(spikes, now: now, keep: HistoryRetention.keep)
        if keptSpikes.count != spikes.count { spikes = keptSpikes }
        let keptRunaways = RecordLines.pruned(pastRunaways, now: now, keep: HistoryRetention.keep)
        if keptRunaways.count != pastRunaways.count { pastRunaways = keptRunaways }
        let keptOutages = RecordLines.pruned(network.outages, now: now, keep: HistoryRetention.keep)
        if keptOutages.count != network.outages.count { network.outages = keptOutages }
        usageSlices = RecordLines.pruned(usageSlices, now: now, keep: HistoryRetention.keep)
        refreshAppUsage()
    }

    /// Lưu phần đang ghi dở. `beforeQuit`: chờ ghi xong vì app sắp thoát.
    func flushJournal(beforeQuit: Bool = false) {
        if beforeQuit { closeRunaways(beforeQuit: true); closeOutage(beforeQuit: true) }
        if let done = spikeDetector.close() {
            spikes.insert(done, at: 0)
            if beforeQuit { spikeStore?.appendNow(done) } else { spikeStore?.append(done) }
        }
        ongoingSpike = nil
        if let slice = usageRecorder.flush() {
            usageSlices.append(slice)
            if beforeQuit { usageStore?.appendNow(slice) } else { usageStore?.append(slice) }
        }
    }

    func clearJournal() {
        spikeDetector = SpikeDetector()
        usageRecorder = AppUsageRecorder()
        runawayDetector = RunawayDetector()
        spikes = []; ongoingSpike = nil; usageSlices = []; appUsage = [:]; pastRunaways = []; activeRunaways = []
        network.outages = []
        outageStore?.removeAll()
        runawayStore?.removeAll()
        spikeStore?.removeAll()
        usageStore?.removeAll()
    }

    // MARK: AI trên máy

    func setAIPageVisible(_ visible: Bool) {
        if visible { localAI.start() } else { localAI.stop() }
    }

    func measureAI(_ model: LocalAIModel) {
        guard aiMeasuring == nil else { return }
        aiMeasuring = model.id
        aiMessage = nil
        localAI.benchmark(model) { [weak self] result in
            guard let self else { return }
            self.aiMeasuring = nil
            guard let result else {
                self.aiMessage = "Không đo được \(model.name). Thử gửi một câu hỏi cho model trong \(model.engine.title) rồi đo lại."
                return
            }
            self.aiResults = Array(([result] + self.aiResults).prefix(Self.aiResultLimit))
            self.aiStore?.append(result)
        }
    }

    // MARK: Phần cứng

    func refreshPorts() { service?.refreshPorts() }

    /// Ghi báo cáo số liệu thô vào thư mục Tải về.
    func saveDiagnostics() {
        diagnosticsMessage = "Đang ghi…"
        service?.diagnostics { [weak self] text in
            DispatchQueue.global(qos: .utility).async {
                let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                let url = folder?.appendingPathComponent("StudioMonitor-chan-doan.txt")
                let saved = url.map { (try? text.write(to: $0, atomically: true, encoding: .utf8)) != nil } ?? false
                DispatchQueue.main.async {
                    if saved { self?.selfWarning = nil }
                    self?.diagnosticsMessage = saved ? "Đã lưu StudioMonitor-chan-doan.txt vào thư mục Tải về."
                        : "Không ghi được vào thư mục Tải về."
                }
            }
        }
    }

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
        updater?.check(userInitiated: true, autoInstall: false, allowPrerelease: settings.receiveBetaUpdates)
    }

    func installUpdate() {
        if case .available(let release) = updateState { updater?.install(release) }
    }

    private func scheduleUpdates() {
        updater?.schedule(enabled: settings.autoCheckUpdates) { [weak self] in
            (self?.settings.autoInstallUpdates ?? false, self?.settings.receiveBetaUpdates ?? false)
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
        recordJournal(s)
        watchRunaways(s)
        // Không còn nơi hiển thị thì bỏ danh sách tiến trình đến muộn.
        var s = s
        if processViewers.isEmpty { s.processes = [] }
        snapshot = s
        var point = HistoryPoint(s)
        if settings.networkCheck {
            point.offline = outageDetector.offlineFraction(at: s.timestamp.timeIntervalSince1970)
            if point.offline != nil { point.latency = network.probes.last?.latency }
        }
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
        if minuteDone != nil {
            refreshInsights()
            refreshJournal()
        }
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

    private func updateDerived(now: Date) {
        insights = activeRunaways.map(\.insight) + HardwareInsights.make(ssd: snapshot?.ssd, ports: snapshot?.ports)
            + InsightEngine.insights(storedBuckets, now: now)
        throttleReport = ThrottleReport.make(storedBuckets)
        dailyWrites = SSDLifespan.dailyWrites(storedBuckets)
    }

    private func refreshInsights() {
        updateDerived(now: Date())
    }

    private func refreshChart(now: TimeInterval = Date().timeIntervalSince1970) {
        let range = settings.range
        if range.usesLiveSamples {
            chart = history.map { HistoryBucket($0) }
            chartTimes = history.map(\.timestamp)
        } else {
            var all = storedBuckets
            if let partial = aggregator.partial { all.append(partial) }
            chart = HistoryDownsampler.slots(all, range: range, now: now)
            chartTimes = HistoryDownsampler.slotTimes(range: range, now: now)
        }
    }

    private func applySettings(old: AppSettings) {
        guard settings != old else { return }
        store?.save(settings)
        if settings.sampleInterval != old.sampleInterval { service?.setInterval(settings.sampleInterval) }
        if settings.journalEnabled != old.journalEnabled {
            if !settings.journalEnabled { flushJournal() }
        }
        if settings.runawayAlerts != old.runawayAlerts, !settings.runawayAlerts { closeRunaways() }
        if needsProcessScan(settings) != needsProcessScan(old) {
            service?.setBackgroundProcessScan(enabled: needsProcessScan(settings))
        }
        if settings.networkCheck != old.networkCheck {
            if !settings.networkCheck { closeOutage(); outageDetector = OutageDetector(); network.probes = [] }
            probes?.setEnabled(settings.networkCheck)
        }
        if settings.chipMetrics != old.chipMetrics { service?.setChipMetrics(enabled: settings.chipMetrics) }
        if (settings.alertsEnabled && !old.alertsEnabled) || (settings.lowBatteryAlerts && !old.lowBatteryAlerts)
            || (settings.runawayAlerts && !old.runawayAlerts) {
            notifier.requestAuthorizationIfNeeded()
        }
        if settings.thresholds != old.thresholds || settings.alertsEnabled != old.alertsEnabled { alerts.reset() }
        if settings.historyRange != old.historyRange { refreshChart() }
        if settings.autoCheckUpdates != old.autoCheckUpdates { scheduleUpdates() }
    }
}
