import StudioCore
import SwiftUI

struct SettingsView: View {
    @Binding var settings: AppSettings
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cài đặt").font(.title2.bold())
            Form {
                Section("Lấy mẫu") {
                    Stepper(value: $settings.sampleInterval,
                            in: MonitorDefaults.minSampleInterval...MonitorDefaults.maxSampleInterval, step: 1) {
                        Text("Cập nhật mỗi \(Int(settings.sampleInterval)) giây")
                    }
                    Toggle("Hiện nhiệt độ trên thanh menu", isOn: $settings.showTemperatureInMenuBar)
                }
                Section("Cảnh báo") {
                    Toggle("Bật thông báo khi vượt ngưỡng", isOn: $settings.alertsEnabled)
                    thresholdSlider("CPU", value: $settings.thresholds.cpuPercent, range: 50...100, unit: "%")
                    thresholdSlider("RAM", value: $settings.thresholds.memoryPercent, range: 50...100, unit: "%")
                    thresholdSlider("Nhiệt độ", value: $settings.thresholds.temperatureCelsius, range: 60...110, unit: "°C")
                }
                .disabled(!settings.alertsEnabled)
            }
            .formStyle(.grouped)
            HStack {
                Text("Phiên bản \(AppInfo.versionString)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Xong", action: onClose).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func thresholdSlider(_ title: String, value: Binding<Double>,
                                 range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(Int(value.wrappedValue))\(unit)")
            Slider(value: value, in: range, step: 1)
        }
    }
}
