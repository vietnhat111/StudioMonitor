import Foundation

/// Mọi hằng số của app nằm ở đây — một nguồn duy nhất.
public enum MonitorDefaults {
    // Lấy mẫu
    public static let sampleInterval: TimeInterval = 2
    public static let minSampleInterval: TimeInterval = 1
    public static let maxSampleInterval: TimeInterval = 10
    /// Số điểm lịch sử giữ trong bộ nhớ (≈ 10 phút với chu kỳ 2 giây).
    public static let historyCapacity = 300

    // Tiến trình
    public static let topProcessCount = 15
    /// Không ai mở cửa sổ hay bảng thả xuống: cảm biến nhiệt chỉ đọc lại sau chừng này giây.
    public static let idleSensorInterval: TimeInterval = 6
    /// Khi không xem danh sách tiến trình, nhật ký chỉ cần quét thưa để đỡ tốn CPU…
    public static let journalProcessInterval: TimeInterval = 10
    /// …trừ khi CPU đã bận từ mức này, lúc đó quét mỗi mẫu để biết đúng app gây ra.
    public static let journalBusyFraction = 0.4

    // Cảnh báo
    public static let cpuAlertPercent: Double = 90
    public static let memoryAlertPercent: Double = 90
    public static let temperatureAlertCelsius: Double = 95
    public static let diskFreeAlertPercent: Double = 10
    public static let diskAlertCooldown: TimeInterval = 6 * 3_600
    public static let alertCooldown: TimeInterval = 300
    /// Phải vượt ngưỡng liên tiếp bao nhiêu lần mới báo (lọc gai nhọn tức thời).
    public static let alertConsecutiveSamples = 3

    // Pin Bluetooth
    public static let lowBatteryPercent = 20

    // Cập nhật
    public static let updateCheckInterval: TimeInterval = 6 * 3_600
    public static let firstUpdateCheckDelay: TimeInterval = 20

    // Phân mức màu
    public static let warningFraction: Double = 0.7
    public static let criticalFraction: Double = 0.9
    /// Bộ nhớ: macOS cố ý dùng RAM trống làm bộ đệm nên 70% là bình thường; chỉ báo khi thật sự căng.
    public static let memoryWarningFraction: Double = 0.85
    public static let memoryCriticalFraction: Double = 0.95
    public static let warningCelsius: Double = 80
    public static let criticalCelsius: Double = 95

    // Giới hạn hợp lệ của cảm biến nhiệt
    public static let minValidCelsius: Double = 1
    public static let maxValidCelsius: Double = 150
}
