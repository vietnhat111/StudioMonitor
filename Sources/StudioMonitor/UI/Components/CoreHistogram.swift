import StudioCore
import SwiftUI

/// Tải từng lõi: bảng nhỏ vẽ cột, trang rộng ghi rõ % từng lõi.
struct CoreHistogram: View {
    let cores: [CoreUsage]
    /// Tên cụm lõi cao / thấp (M5: "Siêu xử lý" / "Hiệu năng").
    var highTitle = "Hiệu năng"
    var lowTitle = "Tiết kiệm điện"
    var barHeight: CGFloat = 40
    @Environment(\.isWideDetail) private var wide

    private var performance: [CoreUsage] { cores.filter { $0.kind == .performance } }
    private var efficiency: [CoreUsage] { cores.filter { $0.kind == .efficiency } }
    private var unknown: [CoreUsage] { cores.filter { $0.kind == .unknown } }

    var body: some View {
        if wide { grid } else { columns }
    }

    private var columns: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 2.5) {
                bars(performance, color: Theme.performance)
                if !performance.isEmpty && !efficiency.isEmpty { Spacer().frame(width: 6) }
                bars(efficiency, color: Theme.efficiency)
                bars(unknown, color: Theme.accent(.cpu))
            }
            .frame(height: barHeight)
            HStack(spacing: 12) {
                if !performance.isEmpty { legend(highTitle, performance, Theme.performance) }
                if !efficiency.isEmpty { legend(lowTitle, efficiency, Theme.efficiency) }
            }
        }
    }

    /// Trang rộng: danh sách từng lõi kèm %, hai cột.
    private var grid: some View {
        VStack(alignment: .leading, spacing: 12) {
            group(highTitle, performance, Theme.performance)
            group(lowTitle, efficiency, Theme.efficiency)
            group("Lõi", unknown, Theme.accent(.cpu))
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ list: [CoreUsage], _ color: Color) -> some View {
        if !list.isEmpty {
            legend(title, list, color)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: 2), spacing: 7) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, core in
                    HStack(spacing: 8) {
                        Text("\(i + 1)").font(Theme.captionFont.monospacedDigit()).foregroundStyle(.secondary)
                            .frame(width: 16, alignment: .trailing)
                        LevelBar(fraction: core.fraction, color: color, height: 6)
                        Text(Format.percentRounded(core.fraction)).font(Theme.valueFont).frame(width: 36, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(CoreClusterName.coreTitle(title)) \(i + 1): \(Format.percentRounded(core.fraction))")
                }
            }
        }
    }

    private func bars(_ list: [CoreUsage], color: Color) -> some View {
        ForEach(list) { core in
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2).fill(color.opacity(Theme.trackOpacity))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [color, color.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                        .frame(height: max(2, geo.size.height * CGFloat(min(1, max(0, core.fraction)))))
                }
            }
            .frame(maxWidth: 14)
            .help("Lõi \(core.id) (\(core.kind == .performance ? highTitle : lowTitle)): \(Format.percent(core.fraction))")
        }
    }

    private func legend(_ title: String, _ list: [CoreUsage], _ color: Color) -> some View {
        let avg = list.isEmpty ? 0 : list.map(\.fraction).reduce(0, +) / Double(list.count)
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(list.count) \(CoreClusterName.coreTitle(title).lowercased())").font(Theme.captionFont).foregroundStyle(.secondary)
            Text(Format.percent(avg)).font(Theme.captionFont.monospacedDigit())
        }
    }
}
