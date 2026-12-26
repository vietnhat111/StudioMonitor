import Foundation

/// Định dạng hiển thị — chỉ một chỗ xử lý cho toàn app.
public enum Format {
    /// Số theo cách viết tiếng Việt: dấu phẩy thập phân. Mọi số hiển thị đều đi qua đây (CSV thì không).
    public static func decimal(_ value: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
    }

    static let units = ["B", "KB", "MB", "GB", "TB", "PB"]
    static let unitStep = 1000.0
    public static let placeholder = "—"

    /// Bộ nhớ RAM: 1 GB = 1024³ như Apple ghi trên máy ("36 GB"). Ổ đĩa và mạng dùng `bytes` (1 GB = 1000³).
    public static func memory(_ value: UInt64) -> String { scaled(Double(value), step: 1024) }

    public static func bytes(_ value: Double) -> String { scaled(value, step: unitStep) }

    private static func scaled(_ value: Double, step: Double) -> String {
        guard value.isFinite, value >= 0 else { return placeholder }
        var x = value
        var i = 0
        while x >= step && i < units.count - 1 { x /= step; i += 1 }
        if i == 0 { return "\(Int(x)) B" }
        return decimal(x, x < 10 ? 1 : 0) + " " + units[i]
    }

    public static func bytes(_ value: UInt64) -> String { bytes(Double(value)) }

    public static func rate(_ bytesPerSecond: Double) -> String {
        bytesPerSecond.isFinite && bytesPerSecond >= 0 ? bytes(bytesPerSecond) + "/s" : placeholder
    }

    /// 0…1 → "42%"
    public static func percent(_ fraction: Double) -> String {
        percentValue(fraction * 100)
    }

    /// 0…1 → "42%" luôn làm tròn số nguyên (cho vòng đo, ô nhỏ).
    public static func percentRounded(_ fraction: Double) -> String {
        guard fraction.isFinite else { return placeholder }
        return String(format: "%.0f", max(0, fraction * 100)) + "%"
    }

    /// 42.3 → "42%"; giá trị nhỏ (<10) giữ 1 chữ số thập phân.
    public static func percentValue(_ value: Double) -> String {
        guard value.isFinite else { return placeholder }
        let v = max(0, value)
        return decimal(v, v < 10 && v > 0 ? 1 : 0) + "%"
    }

    /// Tốc độ gọn cho thanh menu: "1.2M", "340K", "0K" (byte/giây, bỏ "/s").
    public static func compactRate(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond >= 0 else { return placeholder }
        let compactUnits = ["K", "M", "G", "T"]
        var x = bytesPerSecond / unitStep
        var i = 0
        while x >= unitStep && i < compactUnits.count - 1 { x /= unitStep; i += 1 }
        return decimal(x, x < 10 && x >= 0.05 ? 1 : 0) + compactUnits[i]
    }

    /// 8.42 → "8,4 ms"; từ 10 trở lên làm tròn.
    public static func milliseconds(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return placeholder }
        return decimal(value, value < 10 && value > 0 ? 1 : 0) + " ms"
    }

    /// Tốc độ đường truyền (bit/giây): 2_500_000_000 → "2,5 Gb/s".
    public static func linkSpeed(_ bitsPerSecond: Double) -> String {
        let mega = bitsPerSecond / 1_000_000
        guard mega.isFinite, mega > 0 else { return placeholder }
        if mega < 1_000 { return decimal(mega, 0) + " Mb/s" }
        let giga = mega / 1_000
        return decimal(giga, giga == giga.rounded() ? 0 : 1) + " Gb/s"
    }

    public static func rpm(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return placeholder }
        return String(format: "%.0f", value) + " rpm"
    }

    public static func watts(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return placeholder }
        return decimal(value, value < 10 ? 1 : 0) + " W"
    }

    public static func celsius(_ value: Double?) -> String {
        guard let value, value.isFinite else { return placeholder }
        return String(format: "%.0f", value) + "°C"
    }

    /// Một chữ số thập phân, cho danh sách cảm biến: "38.9°C".
    public static func preciseCelsius(_ value: Double?) -> String {
        guard let value, value.isFinite else { return placeholder }
        return decimal(value, 1) + "°C"
    }

    /// Tách chuỗi đã định dạng thành số và đơn vị: "42%" → ("42", "%"), "1,2 MB/s" → ("1,2", "MB/s").
    /// Không bắt đầu bằng số (vd "—") → (chuỗi, "").
    public static func splitUnit(_ text: String) -> (number: String, unit: String) {
        let numberChars = Set("0123456789.,−-")
        let idx = text.firstIndex { !numberChars.contains($0) } ?? text.endIndex
        let number = String(text[..<idx])
        guard number.contains(where: \.isNumber) else { return (text, "") }
        return (number, text[idx...].trimmingCharacters(in: .whitespaces))
    }

    /// 3850 → "3.85 GHz"; 850 → "850 MHz"; nil → "—".
    public static func frequency(_ mhz: Double?) -> String {
        guard let mhz, mhz.isFinite, mhz >= 0 else { return placeholder }
        if mhz >= 1000 { return decimal(mhz / 1000, 2) + " GHz" }
        return String(format: "%.0f MHz", mhz)
    }

    /// Watt chi tiết cho số nhỏ: 0.42 → "0.42 W", 12.3 → "12.3 W" (dấu chấm như các số khác).
    public static func preciseWatts(_ w: Double?) -> String {
        guard let w, w.isFinite, w >= 0 else { return placeholder }
        return decimal(w, w < 10 ? 2 : 1) + " W"
    }
}
