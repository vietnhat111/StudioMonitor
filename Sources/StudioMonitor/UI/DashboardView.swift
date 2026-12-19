import StudioCore
import SwiftUI

/// Cửa sổ dashboard đầy đủ.
struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false

    private let columns = [GridItem(.adaptive(minimum: 280), spacing: Theme.spacing)]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                if let s = model.snapshot {
                    VStack(spacing: Theme.spacing) {
                        LazyVGrid(columns: columns, spacing: Theme.spacing) {
                            CPUCard(snapshot: s)
                            MemoryCard(snapshot: s)
                            GPUCard(snapshot: s)
                            ThermalCard(snapshot: s)
                            FanPowerCard(snapshot: s)
                            NetworkCard(snapshot: s)
                            DiskCard(snapshot: s)
                        }
                        ChartsCard(history: model.history)
                        ProcessListView(processes: s.processes, sort: sortBinding) { model.terminate($0) }
                    }
                    .padding(Theme.spacing)
                } else {
                    ProgressView("Đang đọc số liệu…").padding(40)
                }
            }
        }
        .frame(minWidth: 640, minHeight: 480)
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: $model.settings) { showSettings = false }
        }
    }

    private var header: some View {
        HStack {
            Text("Mac Studio").font(.title3.bold())
            Spacer()
            Button { showSettings = true } label: { Label("Cài đặt", systemImage: "gearshape") }
        }
        .padding(.horizontal, Theme.spacing)
        .padding(.vertical, 8)
    }

    private var sortBinding: Binding<ProcessSort> {
        Binding(get: { model.settings.sort }, set: { model.settings.processSort = $0.rawValue })
    }
}

private struct ChartsCard: View {
    let history: [HistoryPoint]
    private let columns = [GridItem(.adaptive(minimum: 380), spacing: Theme.spacing)]

    var body: some View {
        MetricCard(title: "Lịch sử (≈10 phút)", systemImage: "chart.xyaxis.line") {
            LazyVGrid(columns: columns, spacing: Theme.spacing) {
                chartBlock("CPU / GPU / RAM", MetricCharts.usage(history))
                chartBlock("Nhiệt độ", MetricCharts.temperature(history))
                chartBlock("Mạng", MetricCharts.network(history))
                chartBlock("Ổ đĩa", MetricCharts.disk(history))
                chartBlock("Công suất", MetricCharts.power(history))
            }
        }
    }

    private func chartBlock(_ title: String, _ chart: HistoryChart) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            chart
        }
    }
}
