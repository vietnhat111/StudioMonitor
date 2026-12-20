import StudioCore
import SwiftUI
import WidgetKit

/// Giao diện widget 3 cỡ. Dùng chung cho extension widget và ảnh chụp giao diện trong app.
struct StudioWidgetView: View {
    let payload: WidgetPayload?
    let family: WidgetFamily
    let now: Date

    var body: some View {
        if let p = payload, !p.isStale(now: now) {
            switch family {
            case .systemSmall: SmallWidget(p: p)
            case .systemMedium: MediumWidget(p: p)
            default: LargeWidget(p: p)
            }
        } else {
            StaleWidget(family: family)
        }
    }
}

// MARK: - Thành phần

private enum W {
    static let title = Font.system(size: 11, weight: .semibold)
    static let caption = Font.system(size: 9.5, weight: .medium)
    static let value = Font.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
    static let ringSmall: CGFloat = 52
}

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

private struct MiniRing: View {
    let title: String
    let fraction: Double?
    let kind: MenuBarItemKind
    var size: CGFloat = W.ringSmall

    var body: some View {
        VStack(spacing: 3) {
            RingGauge(fraction: fraction ?? 0, color: Theme.accent(kind), lineWidth: 5.5, size: size) {
                Text(fraction.map(Format.percentRounded) ?? Format.placeholder)
                    .font(.system(size: size * 0.25, weight: .semibold, design: .rounded).monospacedDigit())
            }
            Text(title).font(W.caption).foregroundStyle(.secondary)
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

private func temperatureStat(_ p: WidgetPayload) -> Stat {
    Stat(symbol: "thermometer.medium", color: Theme.level(.forCelsius(p.temperature)), text: Format.celsius(p.temperature))
}

private func powerStat(_ p: WidgetPayload) -> Stat {
    Stat(symbol: "bolt.fill", color: Theme.accent(.power), text: Format.watts(p.power))
}

private func downStat(_ p: WidgetPayload) -> Stat {
    Stat(symbol: "arrow.down", color: Theme.inbound, text: Format.compactRate(p.networkIn) + "/s")
}

private func upStat(_ p: WidgetPayload) -> Stat {
    Stat(symbol: "arrow.up", color: Theme.outbound, text: Format.compactRate(p.networkOut) + "/s")
}

private func batteryColor(_ percent: Int) -> Color {
    Theme.level(MenuBarContentBuilder.batteryLevel(percent, threshold: MonitorDefaults.lowBatteryPercent))
}

// MARK: - Nhỏ

private struct SmallWidget: View {
    let p: WidgetPayload

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("CPU").font(W.title).foregroundStyle(.secondary)
                Spacer()
                temperatureStat(p)
            }
            HStack {
                Spacer()
                RingGauge(fraction: p.cpu, color: Theme.accent(.cpu), lineWidth: 8, size: 70) {
                    Text(Format.percentRounded(p.cpu))
                        .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                }
                Spacer()
            }
            bar("RAM", p.memory, .memory)
            bar("GPU", p.gpu, .gpu)
        }
    }

    private func bar(_ title: String, _ value: Double?, _ kind: MenuBarItemKind) -> some View {
        HStack(spacing: 6) {
            Text(title).font(W.caption).foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
            LevelBar(fraction: value ?? 0, color: Theme.accent(kind), height: 5)
            Text(value.map(Format.percentRounded) ?? Format.placeholder).font(W.caption.monospacedDigit())
                .frame(width: 30, alignment: .trailing)
        }
    }
}

// MARK: - Vừa

private struct MediumWidget: View {
    let p: WidgetPayload

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Header(p: p)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        MiniRing(title: "CPU", fraction: p.cpu, kind: .cpu)
                        MiniRing(title: "GPU", fraction: p.gpu, kind: .gpu)
                        MiniRing(title: "RAM", fraction: p.memory, kind: .memory)
                    }
                    SparkArea(series: [SparkSeries(values: p.cpuHistory, color: Theme.accent(.cpu))],
                              maxValue: 1, height: 26)
                }
                VStack(alignment: .leading, spacing: 6) {
                    temperatureStat(p)
                    powerStat(p)
                    downStat(p)
                    upStat(p)
                }
                .frame(width: 92, alignment: .leading)
            }
        }
    }
}

// MARK: - Lớn

private struct LargeWidget: View {
    let p: WidgetPayload

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Header(p: p)
            HStack(spacing: 14) {
                MiniRing(title: "CPU", fraction: p.cpu, kind: .cpu, size: 60)
                MiniRing(title: "GPU", fraction: p.gpu, kind: .gpu, size: 60)
                MiniRing(title: "RAM", fraction: p.memory, kind: .memory, size: 60)
                VStack(alignment: .leading, spacing: 5) {
                    temperatureStat(p)
                    powerStat(p)
                    downStat(p)
                    upStat(p)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("1 giờ qua").font(W.caption).foregroundStyle(.secondary)
                    Spacer()
                    legend("CPU", Theme.accent(.cpu))
                    legend("RAM", Theme.accent(.memory))
                }
                SparkArea(series: [SparkSeries(values: p.memoryHistory, color: Theme.accent(.memory)),
                                   SparkSeries(values: p.cpuHistory, color: Theme.accent(.cpu))],
                          maxValue: 1, height: 104)
            }
            if !p.batteries.isEmpty {
                VStack(spacing: 8) {
                    ForEach(p.batteries.prefix(3)) { b in
                        HStack(spacing: 8) {
                            Image(systemName: b.deviceKind.symbol).font(.system(size: 10)).foregroundStyle(.secondary)
                                .frame(width: 14)
                            Text(b.name).font(W.caption).lineLimit(1).frame(width: 96, alignment: .leading)
                            LevelBar(fraction: Double(b.percent) / 100, color: batteryColor(b.percent), height: 5)
                            Text("\(b.percent)%").font(W.caption.monospacedDigit())
                                .foregroundStyle(b.percent <= MonitorDefaults.lowBatteryPercent ? Theme.level(.critical) : .primary)
                                .frame(width: 30, alignment: .trailing)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func legend(_ t: String, _ c: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(c).frame(width: 6, height: 6)
            Text(t).font(W.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Chưa có số liệu

private struct StaleWidget: View {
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
