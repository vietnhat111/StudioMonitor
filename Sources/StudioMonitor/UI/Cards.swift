import StudioCore
import SwiftUI

// Các thẻ số liệu dùng chung cho Dashboard và popover từng ô trên thanh menu.

struct CPUCard: View {
    let snapshot: MetricsSnapshot
    private let coreColumns = [GridItem(.adaptive(minimum: 120), spacing: 8)]

    var body: some View {
        MetricCard(title: "CPU", systemImage: MenuBarItemKind.cpu.systemImage) {
            MeterRow(label: "Tổng", fraction: snapshot.cpuTotal, value: Format.percent(snapshot.cpuTotal))
            LazyVGrid(columns: coreColumns, spacing: 6) {
                ForEach(snapshot.cores) { core in
                    MeterRow(label: "\(core.kind.rawValue)\(core.id)", fraction: core.fraction,
                             value: Format.percent(core.fraction), labelWidth: 28)
                }
            }
        }
    }
}

struct MemoryCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        let m = snapshot.memory
        MetricCard(title: "Bộ nhớ", systemImage: MenuBarItemKind.memory.systemImage) {
            MeterRow(label: "Đã dùng", fraction: m.fraction, value: Format.percent(m.fraction), labelWidth: 56)
            StatRow(label: "Đã dùng / Tổng", value: "\(Format.bytes(m.used)) / \(Format.bytes(m.total))")
            StatRow(label: "Ứng dụng", value: Format.bytes(m.app))
            StatRow(label: "Wired", value: Format.bytes(m.wired))
            StatRow(label: "Nén", value: Format.bytes(m.compressed))
            StatRow(label: "Cache", value: Format.bytes(m.cached))
            StatRow(label: "Swap", value: Format.bytes(snapshot.swapUsed))
            if let free = snapshot.memoryFreePercent {
                StatRow(label: "Mức trống (hệ thống)", value: "\(free)%")
            }
        }
    }
}

struct GPUCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        MetricCard(title: "GPU", systemImage: MenuBarItemKind.gpu.systemImage) {
            if let gpu = snapshot.gpu {
                MeterRow(label: "Thiết bị", fraction: gpu.device, value: Format.percent(gpu.device), labelWidth: 56)
                if let r = gpu.renderer {
                    MeterRow(label: "Render", fraction: r, value: Format.percent(r), labelWidth: 56)
                }
                if let mem = gpu.memoryBytes { StatRow(label: "Bộ nhớ GPU", value: Format.bytes(mem)) }
            } else {
                StatRow(label: "GPU", value: Format.placeholder)
            }
        }
    }
}

struct ThermalCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        let t = snapshot.temperatures
        MetricCard(title: "Nhiệt độ", systemImage: MenuBarItemKind.temperature.systemImage) {
            HStack {
                Text("Chip (nóng nhất)").foregroundStyle(.secondary)
                Spacer()
                Text(Format.celsius(t.primary))
                    .foregroundStyle(Theme.color(UsageLevel.forCelsius(t.primary)))
                    .monospacedDigit()
            }
            .font(.callout)
            StatRow(label: "Chip (trung bình)", value: Format.celsius(t.cpuAverage))
            StatRow(label: "Số cảm biến", value: t.sensorCount > 0 ? "\(t.sensorCount)" : Format.placeholder)
        }
    }
}

struct FanPowerCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        MetricCard(title: "Quạt & Điện năng", systemImage: MenuBarItemKind.fan.systemImage) {
            if snapshot.fans.isEmpty {
                StatRow(label: "Quạt", value: Format.placeholder)
            }
            ForEach(snapshot.fans) { fan in
                if let f = fan.fraction {
                    MeterRow(label: "Quạt \(fan.id + 1)", fraction: f, value: Format.rpm(fan.rpm), labelWidth: 52)
                } else {
                    StatRow(label: "Quạt \(fan.id + 1)", value: Format.rpm(fan.rpm))
                }
            }
            Divider()
            StatRow(label: "Công suất toàn máy", value: Format.watts(snapshot.systemPower))
        }
    }
}

struct NetworkCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        MetricCard(title: "Mạng", systemImage: MenuBarItemKind.network.systemImage) {
            StatRow(label: "Tải xuống", value: Format.rate(snapshot.network.inPerSecond))
            StatRow(label: "Tải lên", value: Format.rate(snapshot.network.outPerSecond))
        }
    }
}

struct DiskCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        MetricCard(title: "Ổ đĩa", systemImage: MenuBarItemKind.disk.systemImage) {
            StatRow(label: "Đọc", value: Format.rate(snapshot.disk.inPerSecond))
            StatRow(label: "Ghi", value: Format.rate(snapshot.disk.outPerSecond))
            if let space = snapshot.diskSpace {
                MeterRow(label: "Đầy", fraction: space.usedFraction, value: Format.percent(space.usedFraction))
                StatRow(label: "Còn trống", value: "\(Format.bytes(space.free)) / \(Format.bytes(space.total))")
            }
        }
    }
}

/// Biểu đồ lịch sử theo từng nhóm chỉ số — một chỗ định nghĩa đường nào thuộc biểu đồ nào.
enum MetricCharts {
    static func usage(_ h: [HistoryPoint]) -> HistoryChart {
        HistoryChart(points: h, series: [
            ChartSeries(name: "CPU", color: Theme.cpu) { $0.cpu * 100 },
            ChartSeries(name: "GPU", color: Theme.gpu) { $0.gpu.map { $0 * 100 } },
            ChartSeries(name: "RAM", color: Theme.memory) { $0.memory * 100 },
        ], yDomain: 0...100, yLabel: { "\(Int($0))%" })
    }

    static func temperature(_ h: [HistoryPoint]) -> HistoryChart {
        HistoryChart(points: h, series: [
            ChartSeries(name: "Nhiệt độ", color: Theme.temperature) { $0.temperature },
        ], yLabel: { "\(Int($0))°" })
    }

    static func network(_ h: [HistoryPoint]) -> HistoryChart {
        HistoryChart(points: h, series: [
            ChartSeries(name: "Tải xuống", color: Theme.download) { $0.networkIn },
            ChartSeries(name: "Tải lên", color: Theme.upload) { $0.networkOut },
        ], yLabel: { Format.compactRate($0) })
    }

    static func disk(_ h: [HistoryPoint]) -> HistoryChart {
        HistoryChart(points: h, series: [
            ChartSeries(name: "Đọc", color: Theme.download) { $0.diskRead },
            ChartSeries(name: "Ghi", color: Theme.upload) { $0.diskWrite },
        ], yLabel: { Format.compactRate($0) })
    }

    static func power(_ h: [HistoryPoint]) -> HistoryChart {
        HistoryChart(points: h, series: [
            ChartSeries(name: "Công suất", color: Theme.power) { $0.power },
        ], yLabel: { "\(Int($0)) W" })
    }

    static func single(_ h: [HistoryPoint], name: String, color: Color,
                       _ value: @escaping (HistoryPoint) -> Double?) -> HistoryChart {
        HistoryChart(points: h, series: [ChartSeries(name: name, color: color, value: value)],
                     yDomain: 0...100, yLabel: { "\(Int($0))%" })
    }
}
