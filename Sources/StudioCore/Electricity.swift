import Foundation

/// Biểu giá điện sinh hoạt 5 bậc của EVN, áp dụng từ 1/11/2026, chưa gồm VAT.
/// Khi EVN đổi giá chỉ sửa ở đây; người dùng cũng tự nhập giá khác được.
public enum ElectricityTier: Int, CaseIterable, Identifiable, Sendable {
    case one = 1, two, three, four, five
    public var id: Int { rawValue }

    /// Đồng / kWh.
    public var price: Double {
        switch self {
        case .one: return 1_901
        case .two: return 2_289
        case .three: return 2_894
        case .four: return 3_456
        case .five: return 3_844
        }
    }

    public var title: String {
        switch self {
        case .one: return "Bậc 1 (0–100 kWh)"
        case .two: return "Bậc 2 (101–200 kWh)"
        case .three: return "Bậc 3 (201–400 kWh)"
        case .four: return "Bậc 4 (401–700 kWh)"
        case .five: return "Bậc 5 (từ 701 kWh)"
        }
    }
}

public enum ElectricityCost {
    public static let defaultPrice = ElectricityTier.three.price
    public static let priceRange = 0.0...20_000.0
    static let hoursPerMonth = 24.0 * 30

    public static func cost(wattHours: Double?, price: Double) -> Double? {
        wattHours.map { $0 / 1_000 * price }
    }

    /// Tiền một tháng 30 ngày nếu chạy liên tục ở mức công suất này.
    public static func monthly(watts: Double?, price: Double) -> Double? {
        cost(wattHours: watts.map { $0 * hoursPerMonth }, price: price)
    }

    /// 12345.6 → "12.346 đ".
    public static func format(_ dong: Double?) -> String {
        guard let dong, dong.isFinite, dong >= 0 else { return Format.placeholder }
        let digits = String(Int(dong.rounded()))
        var out = ""
        for (i, c) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(".") }
            out.append(c)
        }
        return out + " đ"
    }
}
