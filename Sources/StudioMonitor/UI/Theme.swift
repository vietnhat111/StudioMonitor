import AppKit
import StudioCore
import SwiftUI

/// Bảng màu — một nguồn duy nhất, dùng cho cả SwiftUI và ảnh vẽ trên thanh menu.
enum Palette {
    static func accent(_ kind: MenuBarItemKind) -> NSColor {
        switch kind {
        case .cpu: return .systemBlue
        case .gpu: return .systemPurple
        case .memory: return .systemGreen
        case .temperature: return .systemOrange
        case .network: return .systemCyan
        case .disk: return .systemIndigo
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

    static let inbound = NSColor.systemCyan     // tải xuống / đọc
    static let outbound = NSColor.systemPink    // tải lên / ghi
    static let cpuSystem = NSColor.systemRed
    static let performance = NSColor.systemBlue
    static let efficiency = NSColor.systemTeal
    static let memApp = NSColor.systemBlue
    static let memWired = NSColor.systemOrange
    static let memCompressed = NSColor.systemPurple
    static let memCache = NSColor.systemGray
}

/// Kích thước, chữ, màu SwiftUI.
enum Theme {
    static func accent(_ kind: MenuBarItemKind) -> Color { Color(nsColor: Palette.accent(kind)) }
    static func level(_ level: UsageLevel) -> Color { Color(nsColor: Palette.level(level)) }
    static let inbound = Color(nsColor: Palette.inbound)
    static let outbound = Color(nsColor: Palette.outbound)

    static let popoverWidth: CGFloat = 340
    static let sectionSpacing: CGFloat = 14
    static let rowSpacing: CGFloat = 6
    static let tileCorner: CGFloat = 14
    static let iconTile: CGFloat = 28

    static let heroFont = Font.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit()
    static let ringFont = Font.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit()
    static let valueFont = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let labelFont = Font.system(size: 12)
    static let captionFont = Font.system(size: 10.5, weight: .medium)

    static let trackOpacity = 0.14
    static let chartHeight: CGFloat = 58
    /// Thang nhiệt độ cho thanh cảm biến.
    static let temperatureScaleMax = 110.0
}
