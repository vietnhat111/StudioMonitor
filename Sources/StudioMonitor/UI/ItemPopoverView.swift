import AppKit
import StudioCore
import SwiftUI

/// Hành động mà UI có thể yêu cầu lớp App thực hiện (mở cửa sổ, thoát…).
struct AppActions {
    let openDashboard: () -> Void
    let quit: () -> Void
}

/// Bảng chi tiết hiện ra khi bấm vào một ô trên thanh menu.
struct ItemPopoverView: View {
    let kind: MenuBarItemKind
    let actions: AppActions
    @EnvironmentObject private var model: AppModel

    static let width: CGFloat = 340

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let s = model.snapshot {
                detail(s)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            HStack {
                Button("Mở Dashboard", action: actions.openDashboard).keyboardShortcut("d")
                Spacer()
                Button("Thoát", action: actions.quit).keyboardShortcut("q")
            }
        }
        .padding(12)
        .frame(width: Self.width)
    }

    @ViewBuilder
    private func detail(_ s: MetricsSnapshot) -> some View {
        let h = model.history
        switch kind {
        case .cpu:
            CPUCard(snapshot: s)
            MetricCharts.single(h, name: "CPU", color: Theme.cpu) { $0.cpu * 100 }
        case .gpu:
            GPUCard(snapshot: s)
            MetricCharts.single(h, name: "GPU", color: Theme.gpu) { $0.gpu.map { $0 * 100 } }
        case .memory:
            MemoryCard(snapshot: s)
            MetricCharts.single(h, name: "RAM", color: Theme.memory) { $0.memory * 100 }
        case .temperature:
            ThermalCard(snapshot: s)
            MetricCharts.temperature(h)
        case .network:
            NetworkCard(snapshot: s)
            MetricCharts.network(h)
        case .disk:
            DiskCard(snapshot: s)
            MetricCharts.disk(h)
        case .fan, .power:
            FanPowerCard(snapshot: s)
            MetricCharts.power(h)
        }
    }
}
