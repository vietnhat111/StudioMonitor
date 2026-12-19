import StudioCore
import SwiftUI

/// Màu và kích thước dùng chung cho toàn UI.
enum Theme {
    static let cardPadding: CGFloat = 14
    static let cardCorner: CGFloat = 12
    static let barHeight: CGFloat = 8
    static let spacing: CGFloat = 12
    static let cardBackground = Color.secondary.opacity(0.08)

    static func color(_ level: UsageLevel) -> Color {
        switch level {
        case .normal: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    static let cpu = Color.blue
    static let gpu = Color.purple
    static let memory = Color.teal
    static let temperature = Color.orange
    static let download = Color.green
    static let upload = Color.pink
    static let power = Color.yellow
}

/// Thanh phần trăm có màu theo mức.
struct UsageBar: View {
    let fraction: Double
    var level: UsageLevel? = nil
    var height: CGFloat = Theme.barHeight

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule()
                    .fill(Theme.color(level ?? UsageLevel.forFraction(fraction)))
                    .frame(width: geo.size.width * CGFloat(min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.3), value: fraction)
    }
}

/// Một dòng "nhãn — thanh — giá trị".
struct MeterRow: View {
    let label: String
    let fraction: Double
    let value: String
    var labelWidth: CGFloat = 44

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.caption).foregroundStyle(.secondary).frame(width: labelWidth, alignment: .leading)
            UsageBar(fraction: fraction)
            Text(value).font(.caption.monospacedDigit()).frame(width: 52, alignment: .trailing)
        }
    }
}

/// Dòng "nhãn: giá trị".
struct StatRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.callout)
    }
}

/// Khung thẻ có tiêu đề.
struct MetricCard<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage).font(.headline)
            content
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.cardCorner).fill(Theme.cardBackground))
    }
}
