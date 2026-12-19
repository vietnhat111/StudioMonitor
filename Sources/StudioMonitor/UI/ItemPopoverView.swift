import AppKit
import StudioCore
import SwiftUI

/// Hành động mà UI có thể yêu cầu lớp App thực hiện (mở cửa sổ, thoát…).
struct AppActions {
    let openDashboard: () -> Void
    let openSettings: () -> Void
    let quit: () -> Void

    static let none = AppActions(openDashboard: {}, openSettings: {}, quit: {})
}

/// Bảng chi tiết hiện ra khi bấm vào một ô trên thanh menu.
struct ItemPopoverView: View {
    let kind: MenuBarItemKind
    let actions: AppActions
    @EnvironmentObject private var model: AppModel

    /// Ô nào hiện danh sách tiến trình trong popover.
    static func showsProcesses(_ kind: MenuBarItemKind) -> Bool { kind == .cpu || kind == .memory }

    var body: some View {
        VStack(spacing: 0) {
            header
            ThinDivider()
            MetricDetailView(kind: kind, showProcesses: Self.showsProcesses(kind))
                .padding(16)
            ThinDivider()
            footer
        }
        .frame(width: Theme.popoverWidth)
    }

    private var header: some View {
        HStack(spacing: 10) {
            IconTile(kind: kind)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title).font(.system(size: 14, weight: .semibold))
                Text(MetricDetailView.subtitle(kind, model.snapshot, model.systemInfo))
                    .font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            FooterButton(title: "Dashboard", symbol: "square.grid.2x2", action: actions.openDashboard)
            FooterButton(title: "Cài đặt", symbol: "gearshape", action: actions.openSettings)
            Spacer()
            FooterButton(title: "Thoát", symbol: "power", action: actions.quit)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }
}

/// Nút chân popover: icon + chữ, nền nổi khi rê chuột.
struct FooterButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.secondary.opacity(hovering ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
