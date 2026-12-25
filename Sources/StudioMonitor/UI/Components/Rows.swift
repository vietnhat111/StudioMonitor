import AppKit
import StudioCore
import SwiftUI

/// Icon chỉ số trên nền màu nhấn nhạt (kiểu Cài đặt hệ thống mới, không gradient sặc sỡ).
struct IconTile: View {
    let kind: MenuBarItemKind
    var size: CGFloat = Theme.iconTile

    var body: some View {
        let c = Theme.accent(kind)
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(c.opacity(0.14))
            .frame(width: size, height: size)
            .overlay(Image(systemName: kind.systemImage)
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(c))
    }
}

/// Thẻ "kính": nền trong mờ nhẹ, viền sáng mảnh, bo góc lớn, bóng mềm.
/// Dùng màu hệ thống (không dùng material) để ảnh xem trước và chế độ "Giảm trong suốt" đều rõ chữ.
struct GlassCard<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(shape.fill(Color(nsColor: .controlBackgroundColor).opacity(scheme == .dark ? 0.55 : 1)))
            .overlay(shape.strokeBorder(scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.06), lineWidth: 1))
            .shadow(color: .black.opacity(scheme == .dark ? 0.2 : 0.04), radius: 6, y: 2)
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
    @Environment(\.infoRowWidth) private var maxWidth

    var body: some View {
        HStack(spacing: 6) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            Text(label).font(Theme.labelFont).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).font(Theme.valueFont).foregroundStyle(valueColor ?? .primary)
        }
        .frame(maxWidth: maxWidth ?? .infinity)
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// Icon của app theo pid (app có giao diện); tiến trình nền dùng biểu tượng chung.
struct ProcessIconView: View {
    let pid: Int32
    var size: CGFloat = 16
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        // Icon app thật (HDR) làm cả ảnh chụp tĩnh bị tối.
        if !isStatic, let icon = NSRunningApplication(processIdentifier: pid)?.icon {
            Image(nsImage: icon).resizable().frame(width: size, height: size)
        } else {
            GenericProcessIcon(size: size)
        }
    }
}

/// Nút nhỏ dạng viên thuốc nền nhạt trong thẻ nội dung.
struct TintButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Theme.tint.opacity(0.14), in: Capsule())
                .foregroundStyle(Theme.tint)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct GenericProcessIcon: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "terminal.fill")
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: size, height: size)
            .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.25))
    }
}
