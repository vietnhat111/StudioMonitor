import StudioCore
import SwiftUI

/// Cột tải từng nhân, nhóm nhân hiệu năng (P) trước, nhân tiết kiệm (E) sau.
struct CoreHistogram: View {
    let cores: [CoreUsage]
    /// Tên cụm nhân cao / thấp (M5: "Siêu xử lý" / "Hiệu năng").
    var highTitle = "Hiệu năng"
    var lowTitle = "Tiết kiệm"
    var barHeight: CGFloat = 40

    private var performance: [CoreUsage] { cores.filter { $0.kind == .performance } }
    private var efficiency: [CoreUsage] { cores.filter { $0.kind == .efficiency } }
    private var unknown: [CoreUsage] { cores.filter { $0.kind == .unknown } }

    var body: some View {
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
            Text("\(title) · \(list.count)").font(Theme.captionFont).foregroundStyle(.secondary)
            Text(Format.percent(avg)).font(Theme.captionFont.monospacedDigit())
        }
    }
}
