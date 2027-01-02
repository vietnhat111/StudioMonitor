import AppKit
import StudioCore
import SwiftUI

/// Màn hình chào lần đầu mở app: số liệu nằm ở đâu, chọn chỉ số nào, bật gì.
struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var launchAtLogin = LoginItemService.isEnabled
    @State private var loginError: String?
    let onDone: () -> Void

    private static let width: CGFloat = 520
    private static let systemSettings = URL(fileURLWithPath: "/System/Applications/System Settings.app")

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Chào mừng đến với Studio Monitor").font(.system(size: 19, weight: .bold))
                    Text("App theo dõi máy Mac trên thanh menu.").font(Theme.labelFont).foregroundStyle(.secondary)
                }
            }
            step(1, "Số liệu nằm trên thanh menu") {
                Text("Bấm vào một ô để xem chi tiết và mở cửa sổ đầy đủ. Nếu không thấy ô nào, mở Cài đặt hệ thống → Thanh menu và bật Studio Monitor.")
                    .font(Theme.labelFont).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Mở Cài đặt hệ thống") { NSWorkspace.shared.open(Self.systemSettings) }
            }
            step(2, "Chọn chỉ số muốn hiện") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2), spacing: 7) {
                    ForEach(MenuBarItemKind.allCases) { kind in
                        Toggle(kind.title, isOn: Binding(
                            get: { model.settings.showsMenuBarItem(kind) },
                            set: { model.settings.setMenuBarItem(kind, visible: $0) }))
                    }
                }
                Text("Đổi lại bất cứ lúc nào ở Cài đặt → Thanh menu.").font(Theme.captionFont).foregroundStyle(.secondary)
            }
            step(3, "Tuỳ chọn") {
                Toggle("Tự mở app khi đăng nhập macOS", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        guard newValue != LoginItemService.isEnabled else { return }
                        loginError = LoginItemService.setEnabled(newValue)
                        launchAtLogin = LoginItemService.isEnabled
                    }
                if let loginError { Text(loginError).font(Theme.captionFont).foregroundStyle(Theme.level(.critical)) }
                Toggle("Thông báo khi nhiệt độ cao, bộ nhớ gần đầy hoặc ổ đĩa sắp đầy", isOn: $model.settings.alertsEnabled)
            }
            ThinDivider()
            HStack {
                Text("Số liệu chỉ lưu trên máy này. Không tài khoản, không quảng cáo.")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
                Spacer()
                Button("Bắt đầu", action: onDone).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: Self.width)
    }

    private func step<Content: View>(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .frame(width: 22, height: 22).background(Color.accentColor, in: Circle())
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                content()
            }
        }
    }
}
