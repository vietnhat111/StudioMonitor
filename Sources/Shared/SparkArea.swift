import StudioCore
import SwiftUI

struct SparkSeries {
    let values: [Double?]
    let color: Color
}

/// Biểu đồ vùng tô gradient, gọn, không trục. `mirrored`: chuỗi thứ 2 vẽ ngược xuống dưới (vào/ra).
/// Giá trị nil = không có số liệu → biểu đồ ngắt đoạn.
struct SparkArea: View {
    let series: [SparkSeries]
    var maxValue: Double? = nil
    var mirrored = false
    var height: CGFloat = Theme.chartHeight
    var topLabel: String? = nil
    var bottomLabel: String? = nil

    private var scaleMax: Double {
        if let maxValue, maxValue > 0 { return maxValue }
        let peak = series.flatMap { $0.values.compactMap { $0 } }.filter(\.isFinite).max() ?? 0
        return max(peak * 1.15, 1e-9)
    }

    var body: some View {
        VStack(spacing: 3) {
            chart
            if topLabel != nil || bottomLabel != nil {
                HStack {
                    if let bottomLabel { caption(bottomLabel) }
                    Spacer()
                    if let topLabel { caption(topLabel) }
                }
            }
        }
    }

    private var chart: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                gridLines(size)
                ForEach(series.indices, id: \.self) { i in
                    let s = series[i]
                    let down = mirrored && i == 1
                    SparkShape(values: s.values, maxValue: scaleMax, mirrored: mirrored, down: down, closed: true)
                        .fill(LinearGradient(colors: [s.color.opacity(0.42), s.color.opacity(0.02)],
                                             startPoint: down ? .bottom : .top,
                                             endPoint: down ? .top : .bottom))
                    SparkShape(values: s.values, maxValue: scaleMax, mirrored: mirrored, down: down, closed: false)
                        .stroke(s.color, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(height: height)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
    }

    private func gridLines(_ size: CGSize) -> some View {
        Path { p in
            let y = mirrored ? size.height / 2 : size.height
            p.move(to: CGPoint(x: 0, y: y - 0.5))
            p.addLine(to: CGPoint(x: size.width, y: y - 0.5))
        }
        .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
    }
}

/// Đường/vùng của một chuỗi số; mỗi đoạn liên tục (không có nil) là một hình riêng.
struct SparkShape: Shape {
    let values: [Double?]
    let maxValue: Double
    let mirrored: Bool
    let down: Bool
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1, maxValue > 0 else { return path }
        let baseline = mirrored ? rect.midY : rect.maxY
        let amplitude = mirrored ? rect.height / 2 : rect.height
        let step = rect.width / CGFloat(values.count - 1)
        let stub = max(1, step * 0.6) // điểm lẻ giữa hai khoảng trống: vẽ vạch ngắn
        var segment: [CGPoint] = []

        func flush() {
            defer { segment.removeAll(keepingCapacity: true) }
            var points = segment
            guard let first = points.first else { return }
            if points.count == 1 { points.append(CGPoint(x: first.x + stub, y: first.y)) }
            path.move(to: first)
            for p in points.dropFirst() { path.addLine(to: p) }
            if closed, let last = points.last {
                path.addLine(to: CGPoint(x: last.x, y: baseline))
                path.addLine(to: CGPoint(x: first.x, y: baseline))
                path.closeSubpath()
            }
        }

        for (i, value) in values.enumerated() {
            guard let v = value, v.isFinite else { flush(); continue }
            let n = CGFloat(min(1, max(0, v / maxValue)))
            segment.append(CGPoint(x: rect.minX + CGFloat(i) * step,
                                   y: down ? baseline + n * amplitude : baseline - n * amplitude))
        }
        flush()
        return path
    }
}
