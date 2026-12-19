import AppKit
import StudioCore
import SwiftUI

/// Ô vuông bo góc có icon trên nền gradient màu chủ đề.
struct IconTile: View {
    let kind: MenuBarItemKind
    var size: CGFloat = Theme.iconTile

    var body: some View {
        let c = Theme.accent(kind)
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(LinearGradient(colors: [c.opacity(0.85), c], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(Image(systemName: kind.systemImage)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white))
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing).font(Theme.captionFont).foregroundStyle(.secondary)
            }
        }
    }
}

/// Dòng "● nhãn ............ giá trị".
struct InfoRow: View {
    let label: String
    let value: String
    var dot: Color? = nil
    var valueColor: Color? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            Text(label).font(Theme.labelFont).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).font(Theme.valueFont).foregroundStyle(valueColor ?? .primary)
        }
    }
}

/// Số lớn kèm chú thích nhỏ và chấm màu.
struct HeroStat: View {
    let caption: String
    let value: String
    var color: Color = .primary
    var symbol: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(color) }
                Text(caption).font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Text(value).font(Theme.heroFont).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

/// Khoảng chia mảnh giữa các phần.
struct ThinDivider: View {
    var body: some View {
        Rectangle().fill(Color.secondary.opacity(0.18)).frame(height: 1)
    }
}

/// Icon của app theo pid (app có giao diện), còn lại dùng biểu tượng chung.
enum ProcessIcon {
    private static let fallback: NSImage = {
        let img = NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: nil) ?? NSImage()
        return img
    }()

    static func image(for pid: Int32) -> NSImage {
        NSRunningApplication(processIdentifier: pid)?.icon ?? fallback
    }
}
