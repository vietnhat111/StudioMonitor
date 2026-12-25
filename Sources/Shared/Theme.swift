import AppKit
import StudioCore
import SwiftUI

/// Bảng màu cho ảnh vẽ trên thanh menu (chế độ "có màu": mỗi ô một màu để phân biệt nhanh).
/// Giao diện trong app dùng `Theme`: màu nhấn của hệ thống, thêm màu phụ khi cần phân biệt nhiều đường.
enum Palette {
    static func accent(_ kind: MenuBarItemKind) -> NSColor {
        switch kind {
        case .cpu: return .systemBlue
        case .gpu: return .systemPurple
        case .memory: return .systemGreen
        case .temperature: return .systemOrange
        case .network: return .systemCyan
        case .disk, .storage: return .systemIndigo
        case .fan: return .systemTeal
        case .power: return .systemYellow
        case .battery: return .systemMint
        }
    }

    static func level(_ level: UsageLevel) -> NSColor {
        switch level {
        case .normal: return .systemGreen
        case .warning: return .systemOrange
        case .critical: return .systemRed
        }
    }

}

/// Kích thước, chữ, màu SwiftUI — phong cách macOS: một màu nhấn (theo Cài đặt hệ thống),
/// xanh/cam/đỏ chỉ để báo mức độ.
enum Theme {
    /// Màu nhấn của hệ thống (người dùng chọn trong Cài đặt → Giao diện).
    static let tint = Color.accentColor
    /// Mọi chỉ số dùng chung màu nhấn; giữ tham số để sau này đổi theo loại nếu cần.
    static func accent(_ kind: MenuBarItemKind) -> Color { tint }
    static func level(_ level: UsageLevel) -> Color { Color(nsColor: Palette.level(level)) }

    // Khi một biểu đồ có nhiều đường, mỗi đường một màu khác hẳn để phân biệt được cả ở nền tối.
    static let second = Color(nsColor: .systemPurple)
    static let third = Color(nsColor: .systemTeal)
    static let neutral = Color(nsColor: .systemGray)
    static let inbound = tint
    static let outbound = second
    static let cpuSystem = second
    static let performance = tint
    static let efficiency = third
    static let memApp = tint
    static let memWired = second
    static let memCompressed = third
    static let memCache = Color(nsColor: .systemGray).opacity(0.5)

    /// Vùng phụ dưới biểu đồ chính của trang chi tiết.
    static let sectionChartHeight: CGFloat = 92

    static let popoverWidth: CGFloat = 340
    static let sectionSpacing: CGFloat = 14
    static let rowSpacing: CGFloat = 6
    static let tileCorner: CGFloat = 18
    static let iconTile: CGFloat = 28

    static let heroFont = Font.system(size: 28, weight: .semibold).monospacedDigit()
    /// Số chính lớn trong popover / trang chi tiết.
    static let bigNumberFont = Font.system(size: 42, weight: .semibold).monospacedDigit()
    static let bigUnitFont = Font.system(size: 20, weight: .medium)
    static let titleFont = Font.system(size: 15, weight: .semibold)
    static let sectionFont = Font.system(size: 12, weight: .semibold)
    static let cardCorner: CGFloat = 18
    static let ringFont = Font.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit()
    static let valueFont = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let labelFont = Font.system(size: 12)
    static let captionFont = Font.system(size: 10.5, weight: .medium)

    static let trackOpacity = 0.14
    static let chartHeight: CGFloat = 78
    /// Thang nhiệt độ cho thanh cảm biến.
    static let temperatureScaleMax = 110.0
}
