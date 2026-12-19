import AppKit
import StudioCore
import SwiftUI

/// Chữ hiển thị trên thanh menu.
struct MenuBarLabel: View {
    let snapshot: MetricsSnapshot?
    let showTemperature: Bool

    var body: some View {
        if let s = snapshot {
            Text(text(s)).monospacedDigit()
        } else {
            Image(systemName: "cpu")
        }
    }

    private func text(_ s: MetricsSnapshot) -> String {
        var parts = ["CPU \(Format.percent(s.cpuTotal))"]
        if showTemperature, let t = s.temperatures.primary { parts.append(Format.celsius(t)) }
        return parts.joined(separator: " · ")
    }
}

/// Bảng nhỏ khi bấm vào biểu tượng trên thanh menu.
struct MenuPanelView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mac Studio").font(.headline)
            if let s = model.snapshot {
                MeterRow(label: "CPU", fraction: s.cpuTotal, value: Format.percent(s.cpuTotal))
                if let gpu = s.gpu {
                    MeterRow(label: "GPU", fraction: gpu.device, value: Format.percent(gpu.device))
                }
                MeterRow(label: "RAM", fraction: s.memory.fraction, value: Format.percent(s.memory.fraction))
                if let space = s.diskSpace {
                    MeterRow(label: "Ổ đĩa", fraction: space.usedFraction, value: Format.percent(space.usedFraction))
                }
                Divider()
                StatRow(label: "Nhiệt độ chip", value: Format.celsius(s.temperatures.primary))
                StatRow(label: "Mạng ↓ / ↑",
                        value: "\(Format.rate(s.network.inPerSecond)) / \(Format.rate(s.network.outPerSecond))")
                StatRow(label: "Đĩa đọc / ghi",
                        value: "\(Format.rate(s.disk.inPerSecond)) / \(Format.rate(s.disk.outPerSecond))")
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Divider()
            HStack {
                Button("Mở Dashboard") { openDashboard() }.keyboardShortcut("d")
                Spacer()
                Button("Thoát") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func openDashboard() {
        openWindow(id: WindowID.dashboard)
        NSApp.activate(ignoringOtherApps: true)
    }
}
