import AppKit
import StudioCore
import SwiftUI

/// Phiên bản đọc từ Info.plist (script build ghi vào từ file VERSION — một nguồn duy nhất).
enum AppInfo {
    static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(version) (\(build))"
    }
}

@main
struct StudioMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Giao diện do AppDelegate dựng bằng AppKit (thanh menu nhiều ô + cửa sổ dashboard).
        Settings { EmptyView() }
    }
}

/// Điểm khởi động: tạo model và nối các thành phần giao diện.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var statusBar: StatusBarController?
    private var dashboard: DashboardWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if PreviewRenderer.runIfRequested() {
            NSApp.terminate(nil)
            return
        }
        let model = AppModel()
        let dashboard = DashboardWindowController(model: model)
        let actions = AppActions(
            openDashboard: { [weak dashboard] in dashboard?.show() },
            openSettings: { [weak dashboard] in dashboard?.show(settings: true) },
            quit: { NSApp.terminate(nil) })
        self.model = model
        self.dashboard = dashboard
        statusBar = StatusBarController(model: model, actions: actions)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// Cửa sổ dashboard, tạo một lần và dùng lại.
final class DashboardWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private let state = DashboardState()
    private var window: NSWindow?
    private static let viewerID = "dashboard"
    private static let defaultSize = NSSize(width: 1180, height: 860)

    init(model: AppModel) {
        self.model = model
    }

    func show(settings: Bool = false) {
        if window == nil {
            let host = NSHostingController(rootView: DashboardView(state: state).environmentObject(model))
            let w = NSWindow(contentViewController: host)
            w.title = "Studio Monitor"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(Self.defaultSize)
            w.center()
            w.setFrameAutosaveName("StudioMonitorDashboard")
            window = w
        }
        model.setProcessViewer(Self.viewerID, active: true)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if settings { state.showSettings = true }
    }

    func windowWillClose(_ notification: Notification) {
        model.setProcessViewer(Self.viewerID, active: false)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        model.setProcessViewer(Self.viewerID, active: false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        model.setProcessViewer(Self.viewerID, active: true)
    }
}
