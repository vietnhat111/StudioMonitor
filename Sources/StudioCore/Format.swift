import Foundation

/// Định dạng hiển thị — chỉ một chỗ xử lý cho toàn app.
public enum Format {
    static let units = ["B", "KB", "MB", "GB", "TB", "PB"]
    static let unitStep = 1000.0
    public static let placeholder = "—"

    public static func bytes(_ value: Double) -> String {
        guard value.isFinite, value >= 0 else { return placeholder }
        var x = value
        var i = 0
        while x >= unitStep && i < units.count - 1 { x /= unitStep; i += 1 }
        if i == 0 { return "\(Int(x)) B" }
        return String(format: x < 10 ? "%.1f" : "%.0f", x) + " " + units[i]
    }

    public static func bytes(_ value: UInt64) -> String { bytes(Double(value)) }

    public static func rate(_ bytesPerSecond: Double) -> String {
        bytesPerSecond.isFinite && bytesPerSecond >= 0 ? bytes(bytesPerSecond) + "/s" : placeholder
    }

    /// 0…1 → "42%"
    public static func percent(_ fraction: Double) -> String {
        percentValue(fraction * 100)
    }

    /// 42.3 → "42%"; giá trị nhỏ (<10) giữ 1 chữ số thập phân.
    public static func percentValue(_ value: Double) -> String {
        guard value.isFinite else { return placeholder }
        let v = max(0, value)
        return (v < 10 && v > 0 ? String(format: "%.1f", v) : String(format: "%.0f", v)) + "%"
    }

    public static func celsius(_ value: Double?) -> String {
        guard let value, value.isFinite else { return placeholder }
        return String(format: "%.0f", value) + "°C"
    }
}
