import StudioCore
import SwiftUI

struct SparkSeries {
    let values: [Double?]
    let color: Color
    /// Tên hiện trong chú thích rê chuột.
    var name: String = ""
    /// Chỉ chuỗi đầu tiên nên tô vùng; các chuỗi phụ chỉ vẽ đường.
    var fill = true
    var dashed = false
}

/// Cấu hình chú thích khi rê chuột: thời điểm từng điểm + cách định dạng giá trị.
struct ChartHover {
    let times: [Date]
    let format: (Double) -> String
    var timeStyle: Date.FormatStyle = .dateTime.hour().minute()
    /// Kiểu ghi giờ dưới trục (gọn hơn chú thích rê chuột).
    var axisStyle: Date.FormatStyle = .dateTime.hour().minute()
}

/// Biểu đồ vùng tô gradient. Mặc định gọn, không trục; môi trường `chartAxis` bật trục số và trục giờ (trang lớn). `mirrored`: chuỗi thứ 2 vẽ ngược xuống dưới (vào/ra).
/// Giá trị nil = không có số liệu → biểu đồ ngắt đoạn. Có `hover` thì rê chuột hiện đường dóng và giá trị.
struct SparkArea: View {
    let series: [SparkSeries]
    var maxValue: Double? = nil
    var mirrored = false
    /// nil → theo môi trường `sparkHeight` (trang lớn đặt cao hơn popover).
    var height: CGFloat? = nil
    var topLabel: String? = nil
    var bottomLabel: String? = nil
    var hover: ChartHover? = nil

    @State private var hoverIndex: Int?
    @Environment(\.sparkHeight) private var envHeight
    @Environment(\.chartAxis) private var showsAxis

    private var scaleMax: Double {
        if let maxValue, maxValue > 0 { return maxValue }
        let peak = series.flatMap { $0.values.compactMap { $0 } }.filter(\.isFinite).max() ?? 0
        return max(peak * 1.15, 1e-9)
    }

    private var count: Int { series.map(\.values.count).max() ?? 0 }

    var body: some View {
        if showsAxis, let hover { axisChart(hover) } else { compactChart }
    }

    private var compactChart: some View {
        VStack(spacing: 3) {
            // Nhãn mức tối đa nằm trên đỉnh, đúng chỗ của nó. Biểu đồ hai chiều thì đây là ghi chú, để ở dưới.
            if let topLabel, !mirrored {
                HStack { Spacer(); caption(topLabel) }
            }
            chart
            if bottomLabel != nil || (mirrored && topLabel != nil) {
                HStack {
                    if let bottomLabel { caption(bottomLabel) }
                    Spacer()
                    if mirrored, let topLabel { caption(topLabel) }
                }
            }
        }
    }

    // MARK: Trục

    private static let axisWidth: CGFloat = 50
    private static let axisGap: CGFloat = 8

    private var gridFractions: [CGFloat] { showsAxis ? [0, 0.25, 0.5, 0.75, 1] : (mirrored ? [0.5] : [0.5, 1]) }

    /// Giá trị tại một vạch ngang, tính từ trên xuống.
    private func axisValue(_ fraction: CGFloat) -> Double {
        mirrored ? scaleMax * abs(1 - 2 * Double(fraction)) : scaleMax * (1 - Double(fraction))
    }

    private func axisChart(_ hover: ChartHover) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: Self.axisGap) {
                GeometryReader { geo in
                    ForEach(gridFractions, id: \.self) { f in
                        caption(hover.format(axisValue(f))).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(width: Self.axisWidth, alignment: .trailing)
                            .position(x: Self.axisWidth / 2, y: geo.size.height * f)
                    }
                }
                .frame(width: Self.axisWidth, height: height ?? envHeight)
                chart
            }
            if let first = hover.times.first, let last = hover.times.last, last > first {
                HStack {
                    ForEach([0, 0.25, 0.5, 0.75, 1], id: \.self) { f in
                        if f > 0 { Spacer(minLength: 4) }
                        caption(first.addingTimeInterval(last.timeIntervalSince(first) * f).formatted(hover.axisStyle)).lineLimit(1)
                    }
                }
                .padding(.leading, Self.axisWidth + Self.axisGap)
            }
        }
    }

    private var chart: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                gridLines(size)
                ForEach(series.indices, id: \.self) { i in
                    let s = series[i]
                    let down = mirrored && i == 1
                    if s.fill || mirrored {
                        SparkShape(values: s.values, maxValue: scaleMax, mirrored: mirrored, down: down, closed: true)
                            .fill(LinearGradient(colors: [s.color.opacity(showsAxis ? 0.50 : 0.75), s.color.opacity(showsAxis ? 0.18 : 0.30)],
                                                 startPoint: down ? .bottom : .top,
                                                 endPoint: down ? .top : .bottom))
                    }
                    SparkShape(values: s.values, maxValue: scaleMax, mirrored: mirrored, down: down, closed: false)
                        .stroke(s.color, style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round,
                                                            dash: s.dashed ? [4, 3] : []))
                }
                if let hover {
                    hoverLayer(size, hover)
                }
            }
        }
        .frame(height: height ?? envHeight)
    }

    // MARK: Rê chuột

    private func x(_ i: Int, _ width: CGFloat) -> CGFloat {
        count > 1 ? CGFloat(i) * width / CGFloat(count - 1) : 0
    }

    private func y(_ v: Double, _ size: CGSize, down: Bool) -> CGFloat {
        let baseline = mirrored ? size.height / 2 : size.height
        let amp = mirrored ? size.height / 2 : size.height
        let n = CGFloat(min(1, max(0, v / scaleMax)))
        return down ? baseline + n * amp : baseline - n * amp
    }

    @ViewBuilder
    private func hoverLayer(_ size: CGSize, _ hover: ChartHover) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let p):
                    guard count > 1 else { return }
                    let i = Int((p.x / max(1, size.width) * CGFloat(count - 1)).rounded())
                    hoverIndex = min(count - 1, max(0, i))
                case .ended:
                    hoverIndex = nil
                }
            }
        if let i = hoverIndex {
            let px = x(i, size.width)
            Path { p in
                p.move(to: CGPoint(x: px, y: 0))
                p.addLine(to: CGPoint(x: px, y: size.height))
            }
            .stroke(Color.primary.opacity(0.25), lineWidth: 1)
            .allowsHitTesting(false)
            ForEach(series.indices, id: \.self) { k in
                if i < series[k].values.count, let v = series[k].values[i], v.isFinite {
                    Circle()
                        .fill(Color(nsColor: .windowBackgroundColor))
                        .overlay(Circle().stroke(series[k].color, lineWidth: 2))
                        .frame(width: 8, height: 8)
                        .position(x: px, y: y(v, size, down: mirrored && k == 1))
                        .allowsHitTesting(false)
                }
            }
            tooltip(i, hover)
                .fixedSize()
                .frame(width: Self.tooltipWidth, alignment: px > size.width / 2 ? .trailing : .leading)
                .offset(x: px > size.width / 2 ? px - Self.tooltipWidth - 8 : px + 8, y: 0)
                .allowsHitTesting(false)
        }
    }

    private static let tooltipWidth: CGFloat = 150

    private func tooltip(_ i: Int, _ hover: ChartHover) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if i < hover.times.count {
                Text(hover.times[i].formatted(hover.timeStyle))
                    .font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary)
            }
            ForEach(series.indices, id: \.self) { k in
                let v = i < series[k].values.count ? series[k].values[i] : nil
                HStack(spacing: 5) {
                    Circle().fill(series[k].color).frame(width: 6, height: 6)
                    if !series[k].name.isEmpty {
                        Text(series[k].name).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Text(v.map(hover.format) ?? "—").font(.system(size: 11, weight: .semibold).monospacedDigit())
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
    }

    // MARK: Phụ

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.secondary)
    }

    private func gridLines(_ size: CGSize) -> some View {
        Path { p in
            for f in gridFractions {
                let yy = size.height * f - 0.5
                p.move(to: CGPoint(x: 0, y: yy))
                p.addLine(to: CGPoint(x: size.width, y: yy))
            }
        }
        .stroke(Color.primary.opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: showsAxis ? [] : [2, 3]))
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

private struct ChartAxisKey: EnvironmentKey {
    static let defaultValue = false
}

private struct SparkHeightKey: EnvironmentKey {
    static let defaultValue = Theme.chartHeight
}

extension EnvironmentValues {
    /// Biểu đồ trong cây view này có trục số và trục giờ.
    var chartAxis: Bool {
        get { self[ChartAxisKey.self] }
        set { self[ChartAxisKey.self] = newValue }
    }

    /// Chiều cao mặc định của biểu đồ lịch sử trong cây view này.
    var sparkHeight: CGFloat {
        get { self[SparkHeightKey.self] }
        set { self[SparkHeightKey.self] = newValue }
    }
}

extension HistoryRange {
    /// Định dạng giờ trong chú thích rê chuột: khoảng tuần cần thêm ngày.
    /// Luôn viết giờ kiểu Việt Nam (24 giờ, ngày/tháng) vì toàn bộ chữ trong app là tiếng Việt.
    var hoverTimeStyle: Date.FormatStyle { baseTimeStyle.locale(Locale(identifier: "vi_VN")) }

    /// Giờ dưới trục biểu đồ: tuần chỉ cần ngày.
    var axisTimeStyle: Date.FormatStyle {
        let style: Date.FormatStyle = self == .week ? .dateTime.day().month(.defaultDigits) : .dateTime.hour().minute()
        return style.locale(Locale(identifier: "vi_VN"))
    }

    private var baseTimeStyle: Date.FormatStyle {
        switch self {
        case .tenMinutes: return .dateTime.hour().minute().second()
        case .hour, .day: return .dateTime.hour().minute()
        case .week: return .dateTime.weekday(.abbreviated).day().month(.defaultDigits).hour().minute()
        }
    }
}
