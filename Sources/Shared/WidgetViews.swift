import StudioCore
import SwiftUI
import WidgetKit

/// Chỉ số người dùng chọn hiển thị trên widget.
enum WidgetMetric: String, CaseIterable, Sendable {
    case cpu, gpu, memory, temperature, power, network

    var title: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "RAM"
        case .temperature: return "Nhiệt độ"
        case .power: return "Điện"
        case .network: return "Mạng ↓"
        }
    }

    var kind: MenuBarItemKind {
        switch self {
        case .cpu: return .cpu
        case .gpu: return .gpu
        case .memory: return .memory
        case .temperature: return .temperature
        case .power: return .power
        case .network: return .network
        }
    }

    var color: Color { Theme.accent(kind) }

    /// Giá trị hiện tại dạng 0…1 cho vòng đo (nhiệt độ theo thang 110°C, điện/mạng theo đỉnh 1 giờ).
    func fraction(_ p: WidgetPayload) -> Double? {
        switch self {
        case .cpu: return p.cpu
        case .gpu: return p.gpu
        case .memory: return p.memory
        case .temperature: return p.temperature.map { $0 / Theme.temperatureScaleMax }
        case .power: return p.power.map { $0 / max(1, Self.peak(p.powerHistory, current: $0)) }
        case .network: return p.networkIn / max(1, Self.peak(p.networkHistory, current: p.networkIn))
        }
    }

    func text(_ p: WidgetPayload) -> String {
        switch self {
        case .cpu: return Format.percentRounded(p.cpu)
        case .gpu: return p.gpu.map(Format.percentRounded) ?? Format.placeholder
        case .memory: return Format.percentRounded(p.memory)
        case .temperature: return Format.celsius(p.temperature)
        case .power: return Format.watts(p.power)
        case .network: return Format.compactRate(p.networkIn)
        }
    }

    func history(_ p: WidgetPayload) -> [Double?] {
        switch self {
        case .cpu: return p.cpuHistory
        case .gpu: return p.gpuHistory
        case .memory: return p.memoryHistory
        case .temperature: return p.temperatureHistory
        case .power: return p.powerHistory
        case .network: return p.networkHistory
        }
    }

    /// Thang biểu đồ: phần trăm cố định 0…1, nhiệt độ theo thang chung, còn lại tự co giãn.
    var chartMax: Double? {
        switch self {
        case .cpu, .gpu, .memory: return 1
        case .temperature: return Theme.temperatureScaleMax
        case .power, .network: return nil
        }
    }

    func level(_ p: WidgetPayload) -> UsageLevel {
        switch self {
        case .temperature: return .forCelsius(p.temperature)
        case .cpu, .gpu: return .forFraction(fraction(p) ?? 0)
        case .memory: return .forMemory(fraction(p) ?? 0)
        case .power, .network: return .normal
        }
    }

    private static func peak(_ h: [Double?], current: Double) -> Double {
        max(current, h.compactMap { $0 }.max() ?? 0) * 1.1
    }
}

/// Cấu hình bố cục widget (lấy từ phần "Sửa tiện ích" của người dùng).
struct WidgetLayout: Equatable {
    var metrics: [WidgetMetric] = [.cpu, .gpu, .memory]
    var chart: WidgetMetric = .cpu
    var showBattery = true

    static let standard = WidgetLayout()
}

/// Giao diện widget 3 cỡ. Dùng chung cho extension widget và ảnh chụp giao diện trong app.
struct StudioWidgetView: View {
    let payload: WidgetPayload?
    let family: WidgetFamily
    let now: Date
    var layout: WidgetLayout = .standard

    var body: some View {
        if let p = payload, !p.isStale(now: now) {
            switch family {
            case .systemSmall: SmallWidget(p: p, layout: layout)
            case .systemMedium: MediumWidget(p: p, layout: layout)
            default: LargeWidget(p: p, layout: layout)
            }
        } else {
            StaleWidget(family: family)
        }
    }
}

// MARK: - Thành phần

enum WidgetFonts {
    static let title = Font.system(size: 11, weight: .semibold)
    static let caption = Font.system(size: 9.5, weight: .medium)
    static let value = Font.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
}

private typealias W = WidgetFonts

private struct Header: View {
    let p: WidgetPayload

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "macstudio").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            Text(p.computerName).font(W.title).lineLimit(1)
            Spacer(minLength: 4)
            Text(p.updated, style: .time).font(W.caption).foregroundStyle(.secondary)
        }
    }
}

private struct MetricRing: View {
    let metric: WidgetMetric
    let p: WidgetPayload
    var size: CGFloat = 52

    var body: some View {
        let text = metric.text(p)
        VStack(spacing: 3) {
            RingGauge(fraction: metric.fraction(p) ?? 0, color: ringColor, lineWidth: max(5, size * 0.1), size: size) {
                Text(text)
                    .font(.system(size: size * (text.count > 4 ? 0.19 : 0.25), weight: .semibold, design: .rounded)
                        .monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 4)
            }
            Text(metric.title).font(W.caption).foregroundStyle(.secondary)
        }
    }

    private var ringColor: Color {
        let lvl = metric.level(p)
        return lvl == .normal ? metric.color : Theme.level(lvl)
    }
}

private struct MetricBar: View {
    let metric: WidgetMetric
    let p: WidgetPayload

    var body: some View {
        HStack(spacing: 6) {
            Text(metric.title).font(W.caption).foregroundStyle(.secondary).frame(width: 34, alignment: .leading)
                .lineLimit(1).minimumScaleFactor(0.7)
            LevelBar(fraction: metric.fraction(p) ?? 0, color: metric.color, height: 5)
            Text(metric.text(p)).font(W.caption.monospacedDigit()).frame(width: 40, alignment: .trailing)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

private struct Stat: View {
    let symbol: String
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .bold)).foregroundStyle(color).frame(width: 12)
            Text(text).font(W.value).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

private struct StatsColumn: View {
    let p: WidgetPayload

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Stat(symbol: "thermometer.medium", color: Theme.level(.forCelsius(p.temperature)),
                 text: Format.celsius(p.temperature))
            Stat(symbol: "bolt.fill", color: Theme.accent(.power), text: Format.watts(p.power))
            Stat(symbol: "arrow.down", color: Theme.inbound, text: Format.compactRate(p.networkIn) + "/s")
            Stat(symbol: "arrow.up", color: Theme.outbound, text: Format.compactRate(p.networkOut) + "/s")
        }
    }
}

private struct MetricChart: View {
    let metric: WidgetMetric
    let p: WidgetPayload
    let height: CGFloat
    var showCaption = true

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if showCaption {
                Text("\(metric.title) · 1 giờ qua").font(W.caption).foregroundStyle(.secondary)
            }
            SparkArea(series: [SparkSeries(values: metric.history(p), color: metric.color)],
                      maxValue: metric.chartMax, height: height)
        }
    }
}

// MARK: - Nhỏ

private struct SmallWidget: View {
    let p: WidgetPayload
    let layout: WidgetLayout

    var body: some View {
        let main = layout.metrics.first ?? .cpu
        let mainText = main.text(p)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(main.title).font(W.title).foregroundStyle(.secondary)
                Spacer()
                if main != .temperature {
                    Stat(symbol: "thermometer.medium", color: Theme.level(.forCelsius(p.temperature)),
                         text: Format.celsius(p.temperature))
                }
            }
            HStack {
                Spacer()
                RingGauge(fraction: main.fraction(p) ?? 0, color: main.color, lineWidth: 8, size: 70) {
                    Text(mainText)
                        .font(.system(size: mainText.count > 4 ? 14 : 18, weight: .semibold, design: .rounded)
                            .monospacedDigit())
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 6)
                }
                Spacer()
            }
            ForEach(Array(layout.metrics.dropFirst().prefix(2)), id: \.self) { MetricBar(metric: $0, p: p) }
        }
    }
}

// MARK: - Vừa

private struct MediumWidget: View {
    let p: WidgetPayload
    let layout: WidgetLayout

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Header(p: p)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        ForEach(Array(layout.metrics.prefix(3)), id: \.self) { MetricRing(metric: $0, p: p) }
                    }
                    MetricChart(metric: layout.chart, p: p, height: 26, showCaption: false)
                }
                StatsColumn(p: p).frame(width: 92, alignment: .leading)
            }
        }
    }
}

// MARK: - Lớn

private struct LargeWidget: View {
    let p: WidgetPayload
    let layout: WidgetLayout

    var body: some View {
        let batteries = layout.showBattery ? Array(p.batteries.prefix(3)) : []
        VStack(alignment: .leading, spacing: 10) {
            Header(p: p)
            HStack(spacing: 14) {
                ForEach(Array(layout.metrics.prefix(3)), id: \.self) { MetricRing(metric: $0, p: p, size: 60) }
                StatsColumn(p: p)
            }
            MetricChart(metric: layout.chart, p: p, height: batteries.isEmpty ? 150 : 104)
            if !batteries.isEmpty {
                VStack(spacing: 8) {
                    ForEach(batteries) { BatteryRow(b: $0) }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct BatteryRow: View {
    let b: WidgetPayload.Battery

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: b.deviceKind.symbol).font(.system(size: 10)).foregroundStyle(.secondary).frame(width: 14)
            Text(b.name).font(W.caption).lineLimit(1).frame(width: 96, alignment: .leading)
            LevelBar(fraction: Double(b.percent) / 100, color: batteryColor(b.percent), height: 5)
            Text("\(b.percent)%").font(W.caption.monospacedDigit())
                .foregroundStyle(b.percent <= MonitorDefaults.lowBatteryPercent ? Theme.level(.critical) : .primary)
                .frame(width: 30, alignment: .trailing)
        }
    }
}

func batteryColor(_ percent: Int) -> Color {
    Theme.level(MenuBarContentBuilder.batteryLevel(percent, threshold: MonitorDefaults.lowBatteryPercent))
}

// MARK: - Widget Pin Bluetooth

/// Widget riêng cho pin thiết bị Bluetooth (vòng tròn từng thiết bị, như widget Pin của Apple).
struct BatteryWidgetView: View {
    let payload: WidgetPayload?
    let family: WidgetFamily
    let now: Date

    var body: some View {
        if let p = payload, !p.isStale(now: now) {
            if p.batteries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 22)).foregroundStyle(.secondary)
                    Text("Chưa có thiết bị Bluetooth báo pin").font(W.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch family {
                case .systemSmall: BatteryGrid(items: Array(p.batteries.prefix(4)), columns: 2, size: 46)
                case .systemMedium: BatteryGrid(items: Array(p.batteries.prefix(4)), columns: 4, size: 58)
                default:
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Pin Bluetooth").font(W.title)
                            Spacer()
                            Text(p.updated, style: .time).font(W.caption).foregroundStyle(.secondary)
                        }
                        ForEach(p.batteries) { BatteryRow(b: $0) }
                        Spacer(minLength: 0)
                    }
                }
            }
        } else {
            StaleWidget(family: family)
        }
    }
}

private struct BatteryGrid: View {
    let items: [WidgetPayload.Battery]
    let columns: Int
    let size: CGFloat

    private var rows: [[WidgetPayload.Battery]] {
        stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min($0 + columns, items.count)]) }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 10) {
                    ForEach(rows[r]) { b in cell(b) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cell(_ b: WidgetPayload.Battery) -> some View {
        VStack(spacing: 4) {
            RingGauge(fraction: Double(b.percent) / 100, color: batteryColor(b.percent), lineWidth: size * 0.1, size: size) {
                Image(systemName: b.deviceKind.symbol).font(.system(size: size * 0.32))
            }
            Text("\(b.percent)%").font(W.value)
            if columns > 2 {
                Text(b.name).font(W.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Chưa có số liệu

struct StaleWidget: View {
    let family: WidgetFamily

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "gauge.with.dots.needle.33percent")
                .font(.system(size: family == .systemSmall ? 26 : 32, weight: .medium))
                .foregroundStyle(Theme.accent(.cpu))
            Text("Mở Studio Monitor")
                .font(.system(size: 12, weight: .semibold))
            Text("Widget cần app đang chạy để có số liệu.")
                .font(W.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Nền chung (cũng dùng cho ảnh chụp giao diện).
struct WidgetBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(colors: scheme == .dark
                       ? [Color(red: 0.13, green: 0.15, blue: 0.24), Color(red: 0.07, green: 0.08, blue: 0.14)]
                       : [Color(red: 0.98, green: 0.98, blue: 1.0), Color(red: 0.92, green: 0.93, blue: 0.97)],
                       startPoint: .top, endPoint: .bottom)
    }
}
