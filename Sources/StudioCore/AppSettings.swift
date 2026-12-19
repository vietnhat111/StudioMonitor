import Foundation

/// Cài đặt người dùng. Giải mã chịu lỗi: thiếu khoá → mặc định, khoá lạ → bỏ qua,
/// giá trị ngoài khoảng → kẹp lại. Thêm trường mới chỉ cần thêm `decodeIfPresent`.
public struct AppSettings: Codable, Equatable, Sendable {
    public var sampleInterval: TimeInterval
    public var alertsEnabled: Bool
    public var thresholds: AlertThresholds
    /// Giữ lại từ 1.0 để chuyển đổi; từ 1.1 thay bằng `menuBarItems`.
    public var showTemperatureInMenuBar: Bool
    public var processSort: String
    /// Các ô trên thanh menu (rawValue của MenuBarItemKind). Từ 1.1.
    public var menuBarItems: [String]
    /// Vẽ biểu đồ nhỏ trong ô CPU/GPU/RAM. Từ 1.1.
    public var menuBarGraphs: Bool
    /// Ô thanh menu có màu (true) hay đơn sắc theo hệ thống (false). Từ 1.2.
    public var menuBarColored: Bool

    public init(sampleInterval: TimeInterval = MonitorDefaults.sampleInterval,
                alertsEnabled: Bool = true,
                thresholds: AlertThresholds = AlertThresholds(),
                showTemperatureInMenuBar: Bool = true,
                processSort: String = ProcessSort.cpu.rawValue,
                menuBarItems: [String]? = nil,
                menuBarGraphs: Bool = true,
                menuBarColored: Bool = true) {
        self.sampleInterval = Self.clampInterval(sampleInterval)
        self.alertsEnabled = alertsEnabled
        self.thresholds = thresholds
        self.showTemperatureInMenuBar = showTemperatureInMenuBar
        self.processSort = processSort
        self.menuBarItems = menuBarItems
            ?? Self.defaultMenuBarItems(showTemperature: showTemperatureInMenuBar).map(\.rawValue)
        self.menuBarGraphs = menuBarGraphs
        self.menuBarColored = menuBarColored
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

    /// Danh sách ô hợp lệ; rỗng (người dùng tắt hết) thì vẫn giữ ô CPU để còn chỗ bấm vào app.
    public var menuBarKinds: [MenuBarItemKind] {
        let kinds = MenuBarItemKind.parse(menuBarItems)
        return kinds.isEmpty ? [.cpu] : kinds
    }

    public func showsMenuBarItem(_ kind: MenuBarItemKind) -> Bool { menuBarKinds.contains(kind) }

    public mutating func setMenuBarItem(_ kind: MenuBarItemKind, visible: Bool) {
        var set = Set(MenuBarItemKind.parse(menuBarItems))
        if visible { set.insert(kind) } else { set.remove(kind) }
        menuBarItems = MenuBarItemKind.allCases.filter(set.contains).map(\.rawValue)
    }

    enum CodingKeys: String, CodingKey {
        case sampleInterval, alertsEnabled, thresholds, showTemperatureInMenuBar, processSort
        case menuBarItems, menuBarGraphs, menuBarColored
    }

    public init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            sampleInterval: (try? c.decodeIfPresent(Double.self, forKey: .sampleInterval)) ?? d.sampleInterval,
            alertsEnabled: (try? c.decodeIfPresent(Bool.self, forKey: .alertsEnabled)) ?? d.alertsEnabled,
            thresholds: (try? c.decodeIfPresent(AlertThresholds.self, forKey: .thresholds)) ?? d.thresholds,
            showTemperatureInMenuBar: (try? c.decodeIfPresent(Bool.self, forKey: .showTemperatureInMenuBar))
                ?? d.showTemperatureInMenuBar,
            processSort: (try? c.decodeIfPresent(String.self, forKey: .processSort)) ?? d.processSort,
            menuBarItems: (try? c.decodeIfPresent([String].self, forKey: .menuBarItems)) ?? nil,
            menuBarGraphs: (try? c.decodeIfPresent(Bool.self, forKey: .menuBarGraphs)) ?? d.menuBarGraphs,
            menuBarColored: (try? c.decodeIfPresent(Bool.self, forKey: .menuBarColored)) ?? d.menuBarColored
        )
    }

    /// Đọc từ JSON; dữ liệu hỏng/rỗng → mặc định (không bao giờ crash).
    public static func decode(_ data: Data?) -> AppSettings {
        guard let data, let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
}
