import StudioCore
import SwiftUI

struct SettingsView: View {
    @Binding var settings: AppSettings
    let onClose: () -> Void

    @State private var launchAtLogin = LoginItemService.isEnabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cài đặt").font(.title2.bold())
            Form {
                Section("Thanh menu") {
                    ForEach(MenuBarItemKind.allCases) { kind in
                        Toggle(isOn: itemBinding(kind)) {
                            Label(kind.title, systemImage: kind.systemImage)
                        }
                    }
                    Toggle("Biểu đồ nhỏ cho CPU / GPU / RAM", isOn: $settings.menuBarGraphs)
                    Toggle("Hiển thị có màu", isOn: $settings.menuBarColored)
                }
                Section("Chung") {
                    Stepper(value: $settings.sampleInterval,
                            in: MonitorDefaults.minSampleInterval...MonitorDefaults.maxSampleInterval, step: 1) {
                        Text("Cập nhật mỗi \(Int(settings.sampleInterval)) giây")
                    }
                    Toggle("Tự mở khi đăng nhập máy", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { newValue in
                            guard newValue != LoginItemService.isEnabled else { return }
                            loginError = LoginItemService.setEnabled(newValue)
                            launchAtLogin = LoginItemService.isEnabled
                        }
                    if let loginError {
                        Text(loginError).font(.caption).foregroundStyle(.red)
                    }
                }
                Section("Cảnh báo") {
                    Toggle("Bật thông báo khi vượt ngưỡng", isOn: $settings.alertsEnabled)
                    Group {
                        thresholdSlider("CPU", value: $settings.thresholds.cpuPercent, range: 50...100, unit: "%")
                        thresholdSlider("RAM", value: $settings.thresholds.memoryPercent, range: 50...100, unit: "%")
                        thresholdSlider("Nhiệt độ", value: $settings.thresholds.temperatureCelsius,
                                        range: 60...110, unit: "°C")
                    }
                    .disabled(!settings.alertsEnabled)
                }
            }
            .formStyle(.grouped)
            HStack {
                Text("Phiên bản \(AppInfo.versionString)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Xong", action: onClose).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460, height: 640)
    }

    private func itemBinding(_ kind: MenuBarItemKind) -> Binding<Bool> {
        Binding(get: { settings.showsMenuBarItem(kind) },
                set: { settings.setMenuBarItem(kind, visible: $0) })
    }

    private func thresholdSlider(_ title: String, value: Binding<Double>,
                                 range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(Int(value.wrappedValue))\(unit)")
            Slider(value: value, in: range, step: 1)
        }
    }
}
