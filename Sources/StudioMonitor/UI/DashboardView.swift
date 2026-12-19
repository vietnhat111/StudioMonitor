import StudioCore
import SwiftUI

/// Cửa sổ dashboard đầy đủ.
struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false

    private let columns = [GridItem(.adaptive(minimum: 280), spacing: Theme.spacing)]

    var body: some View {
        ScrollView {
            if let s = model.snapshot {
                VStack(spacing: Theme.spacing) {
                    LazyVGrid(columns: columns, spacing: Theme.spacing) {
                        CPUCard(snapshot: s)
                        MemoryCard(snapshot: s)
                        GPUThermalCard(snapshot: s)
                        IOCard(snapshot: s)
                    }
                    ChartsCard(history: model.history)
                    ProcessListView(processes: s.processes, sort: sortBinding) { model.terminate($0) }
                }
                .padding(Theme.spacing)
            } else {
                ProgressView("Đang đọc số liệu…").padding(40)
            }
        }
        .frame(minWidth: 640, minHeight: 480)
        .toolbar {
            Button { showSettings = true } label: { Label("Cài đặt", systemImage: "gearshape") }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: $model.settings) { showSettings = false }
        }
        .onAppear { model.dashboardDidAppear() }
        .onDisappear { model.dashboardDidDisappear() }
    }

    private var sortBinding: Binding<ProcessSort> {
        Binding(get: { model.settings.sort }, set: { model.settings.processSort = $0.rawValue })
    }
}

private struct CPUCard: View {
    let snapshot: MetricsSnapshot
    private let coreColumns = [GridItem(.adaptive(minimum: 120), spacing: 8)]

    var body: some View {
        MetricCard(title: "CPU", systemImage: "cpu") {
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

private struct MemoryCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        let m = snapshot.memory
        MetricCard(title: "Bộ nhớ", systemImage: "memorychip") {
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

private struct GPUThermalCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        let t = snapshot.temperatures
        MetricCard(title: "GPU & Nhiệt độ", systemImage: "thermometer.medium") {
            if let gpu = snapshot.gpu {
                MeterRow(label: "GPU", fraction: gpu.device, value: Format.percent(gpu.device))
                if let r = gpu.renderer {
                    MeterRow(label: "Render", fraction: r, value: Format.percent(r))
                }
                if let mem = gpu.memoryBytes { StatRow(label: "Bộ nhớ GPU", value: Format.bytes(mem)) }
            } else {
                StatRow(label: "GPU", value: Format.placeholder)
            }
            Divider()
            HStack {
                Text("Chip (nóng nhất)").foregroundStyle(.secondary)
                Spacer()
                Text(Format.celsius(t.cpuMax ?? t.hottest))
                    .foregroundStyle(Theme.color(UsageLevel.forCelsius(t.primary)))
                    .monospacedDigit()
            }
            .font(.callout)
            StatRow(label: "Chip (trung bình)", value: Format.celsius(t.cpuAverage))
            StatRow(label: "Số cảm biến", value: t.sensorCount > 0 ? "\(t.sensorCount)" : Format.placeholder)
        }
    }
}

private struct IOCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        MetricCard(title: "Mạng & Ổ đĩa", systemImage: "arrow.up.arrow.down") {
            StatRow(label: "Tải xuống", value: Format.rate(snapshot.network.inPerSecond))
            StatRow(label: "Tải lên", value: Format.rate(snapshot.network.outPerSecond))
            Divider()
            StatRow(label: "Đọc đĩa", value: Format.rate(snapshot.disk.inPerSecond))
            StatRow(label: "Ghi đĩa", value: Format.rate(snapshot.disk.outPerSecond))
            if let space = snapshot.diskSpace {
                MeterRow(label: "Đầy", fraction: space.usedFraction, value: Format.percent(space.usedFraction))
                StatRow(label: "Còn trống", value: "\(Format.bytes(space.free)) / \(Format.bytes(space.total))")
            }
        }
    }
}

private struct ChartsCard: View {
    let history: [HistoryPoint]

    var body: some View {
        MetricCard(title: "Lịch sử (≈10 phút)", systemImage: "chart.xyaxis.line") {
            HistoryChart(points: history, series: [
                ChartSeries(name: "CPU", color: Theme.cpu) { $0.cpu * 100 },
                ChartSeries(name: "GPU", color: Theme.gpu) { $0.gpu.map { $0 * 100 } },
                ChartSeries(name: "RAM", color: Theme.memory) { $0.memory * 100 },
            ], yDomain: 0...100, yLabel: { "\(Int($0))%" })
            HistoryChart(points: history, series: [
                ChartSeries(name: "Nhiệt độ", color: Theme.temperature) { $0.temperature },
            ], yLabel: { "\(Int($0))°" })
            HistoryChart(points: history, series: [
                ChartSeries(name: "Tải xuống", color: Theme.download) { $0.networkIn },
                ChartSeries(name: "Tải lên", color: Theme.upload) { $0.networkOut },
            ], yLabel: { Format.rate($0) })
        }
    }
}
