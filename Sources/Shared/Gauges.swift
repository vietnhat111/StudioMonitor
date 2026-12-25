import StudioCore
import SwiftUI

/// Vòng đo có gradient, giữa vòng đặt nội dung tuỳ ý.
struct RingGauge<Center: View>: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 7
    var size: CGFloat = 72
    @ViewBuilder var center: Center

    private var clamped: Double { fraction.isFinite ? min(1, max(0, fraction)) : 0 }

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(Theme.trackOpacity), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(max(clamped, 0.001)))
                .stroke(AngularGradient(colors: [color.opacity(0.55), color],
                                        center: .center,
                                        startAngle: .degrees(0),
                                        endAngle: .degrees(360 * max(clamped, 0.01))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.45), value: clamped)
    }
}

/// Vòng đo hiện phần trăm ở giữa.
struct PercentRing: View {
    let fraction: Double
    let color: Color
    var caption: String? = nil
    var size: CGFloat = 72

    var body: some View {
        RingGauge(fraction: fraction, color: color, size: size) {
            VStack(spacing: 0) {
                Text(Format.percentRounded(fraction)).font(Theme.ringFont)
                if let caption {
                    Text(caption).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Vòng chia nhiều phần màu, số chính ở giữa (vd CPU: ứng dụng + hệ thống).
struct SegmentRing<Center: View>: View {
    let parts: [(fraction: Double, color: Color)]
    var size: CGFloat = 96
    var lineWidth: CGFloat = 11
    @ViewBuilder var center: Center

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(Theme.trackOpacity), lineWidth: lineWidth)
            // Vẽ từ phần cuối ngược về đầu để đầu tròn của phần trước đè lên phần sau.
            ForEach(parts.indices.reversed(), id: \.self) { i in
                let start = total(before: i), end = total(before: i + 1)
                if end - start > 0.002 {
                    Circle().trim(from: start, to: end)
                        .stroke(parts[i].color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            center
        }
        .padding(lineWidth / 2)
        .frame(width: size, height: size)
    }

    private func total(before index: Int) -> CGFloat {
        let sum = parts.prefix(index).reduce(0.0) { $0 + ($1.fraction.isFinite ? max(0, $1.fraction) : 0) }
        return CGFloat(min(1, sum))
    }
}

/// Thanh ngang mảnh, màu theo tham số.
struct LevelBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(Theme.trackOpacity))
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.7), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, fraction)))))
            }
        }
        // Không dùng hiệu ứng: khi danh sách đổi thứ tự, thanh sẽ trượt lệch khỏi dòng chữ của nó.
        .frame(height: height)
    }
}

struct Segment: Identifiable {
    var id: String { label }
    let label: String
    let fraction: Double
    let value: String
    let color: Color
}

/// Thanh chia nhiều đoạn màu (vd: RAM theo loại) kèm chú thích.
struct SegmentBar: View {
    let segments: [Segment]
    var height: CGFloat = 10
    /// false → chỉ hiện chú thích (khi đã có vòng cùng màu bên cạnh).
    var showsBar = true

    private func legend(_ s: Segment) -> some View {
        HStack(spacing: 6) {
            Circle().fill(s.color).frame(width: 7, height: 7)
            Text(s.label).font(Theme.labelFont).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(s.value).font(Theme.valueFont)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsBar { GeometryReader { geo in
                HStack(spacing: 1.5) {
                    ForEach(segments) { s in
                        Rectangle()
                            .fill(s.color)
                            .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, s.fraction))) - 1.5))
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(Theme.trackOpacity))
                .clipShape(Capsule())
            }
            .frame(height: height) }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                ForEach(Array(stride(from: 0, to: segments.count, by: 2)), id: \.self) { i in
                    GridRow {
                        legend(segments[i])
                        if i + 1 < segments.count { legend(segments[i + 1]) } else { Color.clear }
                    }
                }
            }
        }
    }
}
