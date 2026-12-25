import StudioCore
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case menuBar, alerts, general, update
    var id: String { rawValue }

    var title: String {
        switch self {
        case .menuBar: return "Thanh menu"
        case .alerts: return "Cảnh báo"
        case .general: return "Chung"
        case .update: return "Cập nhật"
        }
    }

    var symbol: String {
        switch self {
        case .menuBar: return "menubar.rectangle"
        case .alerts: return "bell.badge"
        case .general: return "gearshape"
        case .update: return "arrow.down.circle"
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State var tab: SettingsTab
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { t in
                    Button { tab = t } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.symbol).font(.system(size: 16))
                            Text(t.title).font(.system(size: 11, weight: .medium))
                        }
                        .frame(width: 92, height: 50)
                        .foregroundStyle(tab == t ? Color.accentColor : Color.secondary)
                        .background(tab == t ? Color.accentColor.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 10)
            ThinDivider()
            Group {
                switch tab {
                case .menuBar: MenuBarSettings(settings: $model.settings)
                case .alerts: AlertSettings(settings: $model.settings)
                case .general: GeneralSettings(settings: $model.settings)
                case .update: UpdateSettings()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            ThinDivider()
            HStack {
                Text("Studio Monitor \(AppInfo.versionString)").font(Theme.captionFont).foregroundStyle(.secondary)
                Spacer()
                Button("Xong", action: onClose).keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 560, height: 620)
    }
}

// MARK: - Thanh menu

private struct MenuBarSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Đánh dấu mục muốn hiện. Kéo để đổi thứ tự từ trái sang phải.")
                .font(Theme.labelFont).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            List {
                ForEach(settings.menuBarOrderForEditing) { kind in
                    row(kind)
                }
                .onMove { settings.moveMenuBarItems(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            .frame(minHeight: 250)
            HStack {
                Text("Cỡ chữ")
                Picker("Cỡ chữ", selection: $settings.textSize) {
                    ForEach(MenuBarTextSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            HStack {
                Text("Kiểu cho mọi ô")
                Menu("Chọn…") {
                    ForEach(MenuBarDisplayMode.allCases) { mode in
                        Button(mode.title) { settings.setModeForAll(mode) }
                    }
                }
                .fixedSize()
            }
            Picker("Nhiệt độ hiện trên thanh menu", selection: $settings.temperatureSource) {
                ForEach(TemperatureSource.allCases) { Text($0.title).tag($0) }
            }
            .fixedSize()
            .disabled(!settings.showsMenuBarItem(.temperature))
            Toggle("Dùng màu cho biểu đồ và khi có cảnh báo", isOn: $settings.menuBarColored)
            Toggle("Gộp tất cả vào một ô để tiết kiệm chỗ",
                   isOn: $settings.menuBarCombined)
        }
        .padding(16)
    }

    private func row(_ kind: MenuBarItemKind) -> some View {
        let shown = settings.showsMenuBarItem(kind)
        let order = settings.menuBarKinds
        return HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            Toggle("", isOn: Binding(get: { shown }, set: { settings.setMenuBarItem(kind, visible: $0) }))
                .labelsHidden().toggleStyle(.checkbox)
            IconTile(kind: kind, size: 22)
            Text(kind.title).frame(width: 110, alignment: .leading)
            Spacer()
            Picker("", selection: Binding(get: { settings.mode(for: kind) }, set: { settings.setMode($0, for: kind) })) {
                ForEach(kind.supportedModes) { Text($0.title).tag($0) }
            }
            .labelsHidden().frame(width: 120, alignment: .trailing).disabled(!shown)
            HStack(spacing: 2) {
                Button { move(kind, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(!shown || order.first == kind)
                Button { move(kind, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(!shown || order.last == kind)
            }
            .buttonStyle(.borderless)
        }
        .opacity(shown ? 1 : 0.55)
        .padding(.vertical, 2)
    }

    /// Nút lên/xuống: dời một bậc trong các ô đang hiện.
    private func move(_ kind: MenuBarItemKind, by delta: Int) {
        let order = settings.menuBarOrderForEditing
        guard let i = order.firstIndex(of: kind) else { return }
        let target = i + delta
        guard target >= 0, target < settings.menuBarKinds.count else { return }
        settings.moveMenuBarItems(fromOffsets: IndexSet(integer: i), toOffset: delta > 0 ? target + 1 : target)
    }
}

// MARK: - Cảnh báo

private struct AlertSettings: View {
    @Binding var settings: AppSettings

    var body: some View {
        Form {
            Section("Tải máy") {
                Toggle("Thông báo khi máy quá tải", isOn: $settings.alertsEnabled)
                Group {
                    slider("CPU", $settings.thresholds.cpuPercent, 50...100, "%")
                    slider("Bộ nhớ", $settings.thresholds.memoryPercent, 50...100, "%")
                    slider("Nhiệt độ chip", $settings.thresholds.temperatureCelsius, 60...110, "°C")
                    slider("Ổ đĩa còn trống dưới", $settings.thresholds.diskFreePercent, 5...30, "%")
                }
                .disabled(!settings.alertsEnabled)
                Text("Báo cả khi máy bị giảm tốc vì nóng.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
                Text("Chỉ báo khi vượt mức liên tục, mỗi loại cách nhau ít nhất \(Int(MonitorDefaults.alertCooldown / 60)) phút.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("App chạy ngầm") {
                Toggle("Báo khi có app chạy ngầm tốn CPU lâu", isOn: $settings.runawayAlerts)
                Picker("Báo sau", selection: $settings.runawayMinutes) {
                    ForEach(RunawayRules.minuteChoices, id: \.self) { Text("\($0) phút").tag($0) }
                }
                .disabled(!settings.runawayAlerts)
                ForEach(settings.runawayIgnored, id: \.self) { name in
                    HStack {
                        Text("Không báo: \(name)").lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Báo lại") { settings.runawayIgnored.removeAll { $0 == name } }
                    }
                }
                Text("Chỉ tính app không mở trước mặt, dùng trung bình từ \(Format.decimal(RunawayRules.minCores, 1)) lõi CPU trở lên.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("Pin Bluetooth") {
                Toggle("Thông báo khi pin chuột, bàn phím, tai nghe sắp hết", isOn: $settings.lowBatteryAlerts)
                Stepper(value: $settings.lowBatteryPercent, in: 5...50, step: 5) {
                    Text("Báo khi còn dưới \(settings.lowBatteryPercent)%")
                }
                .disabled(!settings.lowBatteryAlerts)
            }
        }
        .formStyle(.grouped)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue))\(unit)").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: 1)
        }
    }
}

// MARK: - Chung

private struct GeneralSettings: View {
    @Binding var settings: AppSettings
    @State private var launchAtLogin = LoginItemService.isEnabled
    @State private var loginError: String?
    @State private var confirmsClear = false
    @EnvironmentObject private var model: AppModel

    private var tier: Binding<ElectricityTier?> {
        Binding(get: { ElectricityTier.allCases.first { $0.price == settings.electricityPrice } },
                set: { if let t = $0 { settings.electricityPrice = t.price } })
    }

    var body: some View {
        Form {
            Section("Khởi động") {
                Toggle("Tự mở khi đăng nhập máy", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        guard newValue != LoginItemService.isEnabled else { return }
                        loginError = LoginItemService.setEnabled(newValue)
                        launchAtLogin = LoginItemService.isEnabled
                    }
                if let loginError {
                    Text(loginError).font(Theme.captionFont).foregroundStyle(.red)
                }
            }
            Section("Lấy mẫu") {
                Stepper(value: $settings.sampleInterval,
                        in: MonitorDefaults.minSampleInterval...MonitorDefaults.maxSampleInterval, step: 1) {
                    Text("Cập nhật số liệu mỗi \(Int(settings.sampleInterval)) giây")
                }
                Text("Lịch sử được lưu theo phút trong 7 ngày để xem biểu đồ 1 giờ / 1 ngày / 1 tuần.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("Nhật ký") {
                Toggle("Ghi lúc máy bận và app dùng nhiều", isOn: $settings.journalEnabled)
                Button("Xoá nhật ký", role: .destructive) { confirmsClear = true }
                    .confirmationDialog("Xoá toàn bộ nhật ký?", isPresented: $confirmsClear) {
                        Button("Xoá", role: .destructive) { model.clearJournal() }
                    } message: {
                        Text("Gồm cả các lần mất mạng. Không khôi phục lại được. Biểu đồ lịch sử vẫn giữ nguyên.")
                    }
                Text("Chỉ lưu trong máy này, giữ 7 ngày.").font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("Mạng") {
                Toggle("Đo độ trễ và ghi lại lúc mất mạng", isOn: $settings.networkCheck)
                Text("Nối thử tới 1.1.1.1 (Cloudflare) mỗi 10 giây, không kèm dữ liệu nào. Không trả lời thì thử 8.8.8.8 (Google).")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("Số liệu chip") {
                Toggle("Đọc tần số, điện năng và băng thông bộ nhớ", isOn: $settings.chipMetrics)
                Text("Nếu sau khi cập nhật macOS các số này sai, hãy tắt mục này.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("Giá điện") {
                Picker("Bậc điện của nhà", selection: tier) {
                    ForEach(ElectricityTier.allCases) { Text($0.title).tag(ElectricityTier?.some($0)) }
                    Text("Tự nhập").tag(ElectricityTier?.none)
                }
                TextField("Đồng / kWh", value: $settings.electricityPrice, format: .number.precision(.fractionLength(0)))
                Text("Chọn bậc cao nhất trên hoá đơn điện hằng tháng. Giá EVN từ 1/11/2026, chưa gồm VAT.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Section("Chẩn đoán") {
                Button("Lưu báo cáo phần cứng vào thư mục Tải về") { model.saveDiagnostics() }
                Text(model.diagnosticsMessage ?? "Dùng khi số liệu trông không đúng. Không có số sê-ri, địa chỉ IP hay tên app đang chạy.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Cập nhật

private struct UpdateSettings: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 36)).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(UpdateText.headline(model.updateState)).font(.system(size: 14, weight: .semibold))
                        Text(UpdateText.detail(model.updateState, current: model.currentVersion))
                            .font(Theme.captionFont).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    actionButton
                }
                if case .downloading(_, let p) = model.updateState {
                    ProgressView(value: p)
                }
            }
            Section("Tự động") {
                Toggle("Tự kiểm tra bản mới (mỗi 6 giờ)", isOn: $model.settings.autoCheckUpdates)
                Toggle("Tự tải và cài bản mới", isOn: $model.settings.autoInstallUpdates)
                    .disabled(!model.settings.autoCheckUpdates)
                Toggle("Nhận bản thử", isOn: $model.settings.receiveBetaUpdates)
                Text("Dùng sớm tính năng mới, có thể còn lỗi.")
                    .font(Theme.captionFont).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text("App tự thay bản cũ rồi mở lại sau vài giây. Nếu có lỗi, bản cũ được giữ nguyên.")
                    .font(Theme.captionFont).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if case .available(let r) = model.updateState {
                Section("Có gì mới trong bản \(r.version?.description ?? "")\(r.prerelease ? " (bản thử)" : "")") {
                    ReleaseNotesView(markdown: r.notes)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var actionButton: some View {
        switch model.updateState {
        case .available:
            Button("Cập nhật ngay") { model.installUpdate() }.buttonStyle(.borderedProminent)
        case .checking, .downloading, .installing:
            ProgressView().controlSize(.small)
        default:
            Button("Kiểm tra ngay") { model.checkForUpdates() }
        }
    }
}

/// Chữ trạng thái cập nhật — một chỗ.
enum UpdateText {
    static func headline(_ s: UpdateState) -> String {
        switch s {
        case .idle: return "Cập nhật"
        case .checking: return "Đang kiểm tra…"
        case .upToDate: return "Bạn đang dùng bản mới nhất"
        case .available(let r): return "Có bản \(r.prerelease ? "thử" : "mới") \(r.version?.short ?? "")"
        case .downloading: return "Đang tải bản mới…"
        case .installing: return "Đang cài, app sẽ tự mở lại…"
        case .failed: return "Không cập nhật được"
        }
    }

    static func detail(_ s: UpdateState, current: AppVersion?) -> String {
        let now = "Bản hiện tại: \(current?.description ?? AppInfo.versionString)."
        switch s {
        case .upToDate(let at):
            return now + " Kiểm tra lúc \(at.formatted(date: .omitted, time: .shortened))."
        case .failed(let message):
            return message
        case .available(let r):
            return now + " Bản mới: \(r.version?.description ?? r.tag)."
        default:
            return now
        }
    }
}

/// Hiển thị ghi chú phát hành (tiêu đề, gạch đầu dòng hai cấp, đoạn văn).
struct ReleaseNotesView: View {
    let markdown: String

    var body: some View {
        let lines = ReleaseNotes.parse(markdown)
        VStack(alignment: .leading, spacing: 6) {
            if lines.isEmpty {
                Text("Bản này chưa có ghi chú.").foregroundStyle(.secondary)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                switch line {
                case .heading(let t):
                    Text(t).font(.system(size: 13, weight: .semibold)).padding(.top, 4)
                case .bullet(let t, let level):
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Circle().fill(level == 0 ? Color.accentColor : Color.secondary)
                            .frame(width: level == 0 ? 6 : 4, height: level == 0 ? 6 : 4)
                            .offset(y: -2)
                        Text(LocalizedStringKey(t)).font(Theme.labelFont).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(level) * 16)
                case .text(let t):
                    Text(LocalizedStringKey(t)).font(Theme.labelFont).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Cửa sổ "Có gì mới" hiện một lần sau khi tự cập nhật.
struct WhatsNewView: View {
    let version: String
    let notes: String
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Đã cập nhật lên \(version)").font(.system(size: 18, weight: .bold))
                    Text("Bản cũ đã được gỡ, Studio Monitor đang chạy bản mới.")
                        .font(Theme.labelFont).foregroundStyle(.secondary)
                }
            }
            .padding(20)
            ThinDivider()
            ScrollView {
                ReleaseNotesView(markdown: notes).padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
            ThinDivider()
            HStack {
                Spacer()
                Button("Tuyệt vời", action: onClose).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
            .padding(14)
        }
        .frame(width: 480, height: 520)
    }
}
