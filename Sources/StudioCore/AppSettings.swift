import Foundation

/// Cài đặt người dùng. Giải mã chịu lỗi: thiếu khoá → mặc định, khoá lạ → bỏ qua,
/// giá trị ngoài khoảng → kẹp lại. Thêm trường mới chỉ cần thêm một dòng `decodeIfPresent`.
public struct AppSettings: Codable, Equatable, Sendable {
    public var sampleInterval: TimeInterval
    public var alertsEnabled: Bool
    public var thresholds: AlertThresholds
    /// Từ 1.0, chỉ còn dùng để chuyển đổi.
    public var showTemperatureInMenuBar: Bool
    public var processSort: String
    /// Các ô trên thanh menu theo thứ tự hiển thị (rawValue của MenuBarItemKind). Từ 1.1.
    public var menuBarItems: [String]
    /// Từ 1.1, chỉ còn dùng để chuyển đổi: false → mặc định mọi ô ở kiểu "Chỉ số".
    public var menuBarGraphs: Bool
    /// Ô thanh menu có màu (true) hay đơn sắc theo hệ thống (false). Từ 1.2.
    public var menuBarColored: Bool
    /// Kiểu hiển thị riêng từng ô: kind → MenuBarDisplayMode. Từ 1.3.
    public var menuBarModes: [String: String]
    /// Khoảng thời gian xem biểu đồ (HistoryRange). Từ 1.3.
    public var historyRange: String
    /// Cảnh báo pin Bluetooth yếu. Từ 1.3.
    public var lowBatteryAlerts: Bool
    public var lowBatteryPercent: Int
    /// Tự kiểm tra và tự cài bản mới. Từ 1.3.
    public var autoCheckUpdates: Bool
    public var autoInstallUpdates: Bool
    /// Gộp tất cả ô thành một ô trên thanh menu (như Combined của iStat). Từ 1.5.
    public var menuBarCombined: Bool
    /// Nhận cả bản thử (Pre-release) khi tự cập nhật. Từ 1.5.0 b14.
    public var receiveBetaUpdates: Bool
    /// Đọc tần số / điện năng chip qua IOReport (API riêng của Apple). Từ 1.5.0 b20.
    public var chipMetrics: Bool
    /// Giá điện (đồng / kWh) để quy ra tiền. Từ 1.5.0 b22.
    public var electricityPrice: Double
    /// Nhiệt độ hiện trên thanh menu (TemperatureSource). Từ 1.5.0 b26.
    public var menuBarTemperature: String

    /// Cỡ chữ thanh menu. Từ 1.6.0 b45.
    public var menuBarTextSize: String
    public var textSize: MenuBarTextSize {
        get { MenuBarTextSize(rawValue: menuBarTextSize) ?? .medium }
        set { menuBarTextSize = newValue.rawValue }
    }
    /// Đo độ trễ và ghi lúc mất mạng (nối thử ra Internet theo nhịp). Từ 1.6.0 b48.
    public var networkCheck: Bool
    /// Đã xem màn hình chào lần đầu. Từ 1.6.0 b65.
    public var welcomeDone: Bool
    /// Ghi nhật ký máy bận và lượng dùng theo app. Từ 1.5.0 b31.
    public var journalEnabled: Bool
    /// Báo khi có app chạy ngầm tốn CPU lâu. Từ 1.5.0 b34.
    public var runawayAlerts: Bool
    public var runawayMinutes: Int
    /// Tên các app không cần báo.
    public var runawayIgnored: [String]

    public var temperatureSource: TemperatureSource {
        get { TemperatureSource(rawValue: menuBarTemperature) ?? .hottest }
        set { menuBarTemperature = newValue.rawValue }
    }

    public init(sampleInterval: TimeInterval = MonitorDefaults.sampleInterval,
                alertsEnabled: Bool = true,
                thresholds: AlertThresholds = AlertThresholds(),
                showTemperatureInMenuBar: Bool = true,
                processSort: String = ProcessSort.cpu.rawValue,
                menuBarItems: [String]? = nil,
                menuBarGraphs: Bool = true,
                menuBarColored: Bool = true,
                menuBarModes: [String: String] = [:],
                historyRange: String = HistoryRange.tenMinutes.rawValue,
                lowBatteryAlerts: Bool = true,
                lowBatteryPercent: Int = MonitorDefaults.lowBatteryPercent,
                autoCheckUpdates: Bool = true,
                autoInstallUpdates: Bool = true,
                menuBarCombined: Bool = false,
                receiveBetaUpdates: Bool = false,
                chipMetrics: Bool = true,
                electricityPrice: Double = ElectricityCost.defaultPrice,
                menuBarTemperature: String = TemperatureSource.hottest.rawValue,
                journalEnabled: Bool = true,
                runawayAlerts: Bool = true,
                runawayMinutes: Int = RunawayRules.defaultMinutes,
                runawayIgnored: [String] = [],
                menuBarTextSize: String = MenuBarTextSize.medium.rawValue,
                networkCheck: Bool = true,
                welcomeDone: Bool = false) {
        self.sampleInterval = Self.clampInterval(sampleInterval)
        self.alertsEnabled = alertsEnabled
        self.thresholds = thresholds
        self.showTemperatureInMenuBar = showTemperatureInMenuBar
        self.processSort = processSort
        self.menuBarItems = menuBarItems
            ?? Self.defaultMenuBarItems(showTemperature: showTemperatureInMenuBar).map(\.rawValue)
        self.menuBarGraphs = menuBarGraphs
        self.menuBarColored = menuBarColored
        self.menuBarModes = menuBarModes
        self.historyRange = historyRange
        self.lowBatteryAlerts = lowBatteryAlerts
        self.lowBatteryPercent = min(50, max(5, lowBatteryPercent))
        self.autoCheckUpdates = autoCheckUpdates
        self.autoInstallUpdates = autoInstallUpdates
        self.menuBarCombined = menuBarCombined
        self.receiveBetaUpdates = receiveBetaUpdates
        self.chipMetrics = chipMetrics
        self.menuBarTemperature = menuBarTemperature
        self.journalEnabled = journalEnabled
        self.runawayAlerts = runawayAlerts
        self.runawayMinutes = RunawayRules.minuteChoices.contains(runawayMinutes) ? runawayMinutes : RunawayRules.defaultMinutes
        self.runawayIgnored = runawayIgnored
        self.menuBarTextSize = menuBarTextSize
        self.networkCheck = networkCheck
        self.welcomeDone = welcomeDone
        self.electricityPrice = electricityPrice.isFinite
            ? min(ElectricityCost.priceRange.upperBound, max(0, electricityPrice)) : ElectricityCost.defaultPrice
    }

    public static func clampInterval(_ v: TimeInterval) -> TimeInterval {
        guard v.isFinite else { return MonitorDefaults.sampleInterval }
        return min(MonitorDefaults.maxSampleInterval, max(MonitorDefaults.minSampleInterval, v))
    }

    /// Chuyển đổi từ 1.0: ai đã tắt nhiệt độ trên thanh menu thì giữ nguyên lựa chọn đó.
    static func defaultMenuBarItems(showTemperature: Bool) -> [MenuBarItemKind] {
        MenuBarItemKind.defaultItems.filter { showTemperature || $0 != .temperature }
    }

    public var sort: ProcessSort { ProcessSort(rawValue: processSort) ?? .cpu }
    public var range: HistoryRange { HistoryRange(rawValue: historyRange) ?? .tenMinutes }

    // MARK: Thanh menu

    /// Danh sách ô theo thứ tự; rỗng thì vẫn giữ ô CPU để còn chỗ bấm vào app.
    public var menuBarKinds: [MenuBarItemKind] {
        let kinds = MenuBarItemKind.parse(menuBarItems)
        return kinds.isEmpty ? [.cpu] : kinds
    }

    public func showsMenuBarItem(_ kind: MenuBarItemKind) -> Bool { menuBarKinds.contains(kind) }

    /// Bật thêm ô thì đặt cuối hàng; tắt thì bỏ ra, giữ nguyên thứ tự các ô khác.
    public mutating func setMenuBarItem(_ kind: MenuBarItemKind, visible: Bool) {
        var kinds = MenuBarItemKind.parse(menuBarItems)
        kinds.removeAll { $0 == kind }
        if visible { kinds.append(kind) }
        menuBarItems = kinds.map(\.rawValue)
    }

    /// Thứ tự đầy đủ cho màn hình cài đặt: ô đang hiện (theo thứ tự) rồi tới ô đang ẩn.
    public var menuBarOrderForEditing: [MenuBarItemKind] {
        let shown = MenuBarItemKind.parse(menuBarItems)
        return shown + MenuBarItemKind.allCases.filter { !shown.contains($0) }
    }

    /// Dời ô (theo danh sách `menuBarOrderForEditing`) — giống `Array.move(fromOffsets:toOffset:)`.
    public mutating func moveMenuBarItems(fromOffsets source: IndexSet, toOffset destination: Int) {
        var order = menuBarOrderForEditing
        let moving = source.sorted().map { order[$0] }
        let before = source.filter { $0 < destination }.count
        for i in source.sorted(by: >) { order.remove(at: i) }
        order.insert(contentsOf: moving, at: min(order.count, max(0, destination - before)))
        let shown = Set(MenuBarItemKind.parse(menuBarItems))
        menuBarItems = order.filter(shown.contains).map(\.rawValue)
    }

    public func mode(for kind: MenuBarItemKind) -> MenuBarDisplayMode {
        if let raw = menuBarModes[kind.rawValue], let m = MenuBarDisplayMode(rawValue: raw),
           kind.supportedModes.contains(m) { return m }
        let fallback: MenuBarDisplayMode = menuBarGraphs ? .stacked : .value
        return kind.supportedModes.contains(fallback) ? fallback : .full
    }

    /// Đặt một kiểu cho mọi ô; ô không có kiểu đó thì về mặc định.
    public mutating func setModeForAll(_ mode: MenuBarDisplayMode) {
        for kind in MenuBarItemKind.allCases {
            menuBarModes[kind.rawValue] = kind.supportedModes.contains(mode) ? mode.rawValue : nil
        }
    }

    public mutating func setMode(_ mode: MenuBarDisplayMode, for kind: MenuBarItemKind) {
        menuBarModes[kind.rawValue] = mode.rawValue
    }

    // MARK: Codable

    enum CodingKeys: String, CodingKey {
        case sampleInterval, alertsEnabled, thresholds, showTemperatureInMenuBar, processSort
        case menuBarItems, menuBarGraphs, menuBarColored, menuBarModes, historyRange
        case lowBatteryAlerts, lowBatteryPercent, autoCheckUpdates, autoInstallUpdates, menuBarCombined
        case receiveBetaUpdates, chipMetrics, electricityPrice, menuBarTemperature, journalEnabled
        case runawayAlerts, runawayMinutes, runawayIgnored, menuBarTextSize, networkCheck, welcomeDone
    }

    public init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ type: T.Type, _ key: CodingKeys) -> T? {
            (try? c.decodeIfPresent(type, forKey: key)) ?? nil
        }
        self.init(
            sampleInterval: value(Double.self, .sampleInterval) ?? d.sampleInterval,
            alertsEnabled: value(Bool.self, .alertsEnabled) ?? d.alertsEnabled,
            thresholds: value(AlertThresholds.self, .thresholds) ?? d.thresholds,
            showTemperatureInMenuBar: value(Bool.self, .showTemperatureInMenuBar) ?? d.showTemperatureInMenuBar,
            processSort: value(String.self, .processSort) ?? d.processSort,
            menuBarItems: value([String].self, .menuBarItems),
            menuBarGraphs: value(Bool.self, .menuBarGraphs) ?? d.menuBarGraphs,
            menuBarColored: value(Bool.self, .menuBarColored) ?? d.menuBarColored,
            menuBarModes: value([String: String].self, .menuBarModes) ?? d.menuBarModes,
            historyRange: value(String.self, .historyRange) ?? d.historyRange,
            lowBatteryAlerts: value(Bool.self, .lowBatteryAlerts) ?? d.lowBatteryAlerts,
            lowBatteryPercent: value(Int.self, .lowBatteryPercent) ?? d.lowBatteryPercent,
            autoCheckUpdates: value(Bool.self, .autoCheckUpdates) ?? d.autoCheckUpdates,
            autoInstallUpdates: value(Bool.self, .autoInstallUpdates) ?? d.autoInstallUpdates,
            menuBarCombined: value(Bool.self, .menuBarCombined) ?? d.menuBarCombined,
            receiveBetaUpdates: value(Bool.self, .receiveBetaUpdates) ?? d.receiveBetaUpdates,
            chipMetrics: value(Bool.self, .chipMetrics) ?? d.chipMetrics,
            electricityPrice: value(Double.self, .electricityPrice) ?? d.electricityPrice,
            menuBarTemperature: value(String.self, .menuBarTemperature) ?? d.menuBarTemperature,
            journalEnabled: value(Bool.self, .journalEnabled) ?? d.journalEnabled,
            runawayAlerts: value(Bool.self, .runawayAlerts) ?? d.runawayAlerts,
            runawayMinutes: value(Int.self, .runawayMinutes) ?? d.runawayMinutes,
            runawayIgnored: value([String].self, .runawayIgnored) ?? d.runawayIgnored,
            menuBarTextSize: value(String.self, .menuBarTextSize) ?? d.menuBarTextSize,
            networkCheck: value(Bool.self, .networkCheck) ?? d.networkCheck,
            welcomeDone: value(Bool.self, .welcomeDone) ?? d.welcomeDone
        )
    }

    /// Đọc từ JSON; dữ liệu hỏng/rỗng → mặc định (không bao giờ crash).
    public static func decode(_ data: Data?) -> AppSettings {
        guard let data, let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
}
