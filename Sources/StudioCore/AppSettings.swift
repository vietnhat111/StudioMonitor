import Foundation

/// Cài đặt người dùng. Giải mã chịu lỗi: thiếu khoá → mặc định, khoá lạ → bỏ qua,
/// giá trị ngoài khoảng → kẹp lại. Thêm trường mới chỉ cần thêm `decodeIfPresent`.
public struct AppSettings: Codable, Equatable, Sendable {
    public var sampleInterval: TimeInterval
    public var alertsEnabled: Bool
    public var thresholds: AlertThresholds
    public var showTemperatureInMenuBar: Bool
    public var processSort: String

    public init(sampleInterval: TimeInterval = MonitorDefaults.sampleInterval,
                alertsEnabled: Bool = true,
                thresholds: AlertThresholds = AlertThresholds(),
                showTemperatureInMenuBar: Bool = true,
                processSort: String = ProcessSort.cpu.rawValue) {
        self.sampleInterval = Self.clampInterval(sampleInterval)
        self.alertsEnabled = alertsEnabled
        self.thresholds = thresholds
        self.showTemperatureInMenuBar = showTemperatureInMenuBar
        self.processSort = processSort
    }

    public static func clampInterval(_ v: TimeInterval) -> TimeInterval {
        guard v.isFinite else { return MonitorDefaults.sampleInterval }
        return min(MonitorDefaults.maxSampleInterval, max(MonitorDefaults.minSampleInterval, v))
    }

    public var sort: ProcessSort { ProcessSort(rawValue: processSort) ?? .cpu }

    enum CodingKeys: String, CodingKey {
        case sampleInterval, alertsEnabled, thresholds, showTemperatureInMenuBar, processSort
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
            processSort: (try? c.decodeIfPresent(String.self, forKey: .processSort)) ?? d.processSort
        )
    }

    /// Đọc từ JSON; dữ liệu hỏng/rỗng → mặc định (không bao giờ crash).
    public static func decode(_ data: Data?) -> AppSettings {
        guard let data, let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
}
