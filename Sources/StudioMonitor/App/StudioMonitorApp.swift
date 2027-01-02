import AppKit
import Combine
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
    private var whatsNewWindow: NSWindow?
    private var welcomeWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if PreviewRenderer.runIfRequested() {
            NSApp.terminate(nil)
            return
        }
        let demo = PreviewRenderer.demo
        let model = demo == nil ? AppModel() : PreviewRenderer.demoModel()
        let dashboard = DashboardWindowController(model: model)
        // Máy build: tự lưu báo cáo phần cứng sau N giây để kiểm tra nội dung báo cáo.
        if let delay = ProcessInfo.processInfo.environment["STUDIO_SAVE_REPORT_AFTER"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak model] in model?.saveDiagnostics() }
        }
        let actions = AppActions(
            openDashboard: { [weak dashboard] in dashboard?.show() },
            openSettings: { [weak dashboard, weak model] in
                let pendingUpdate: Bool
                if case .available = model?.updateState { pendingUpdate = true } else { pendingUpdate = false }
                dashboard?.show(settings: pendingUpdate ? .update : .menuBar)
            },
            quit: { AppQuit.quit() })
        self.model = model
        self.dashboard = dashboard
        AppQuit.beforeForcedExit = { [weak model] in model?.flushJournal(beforeQuit: true) }
        model.onOpenJournal = { [weak dashboard] in dashboard?.show(page: .journal) }
        model.onOpenDiagnostics = { [weak dashboard] in dashboard?.show(settings: .general) }
        statusBar = StatusBarController(model: model, actions: actions)
        model.$whatsNew
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                if let note { self?.showWhatsNew(note) }
            }
            .store(in: &cancellables)
        // Lần đầu mở app: chỉ cách dùng. Máy build tắt bằng biến môi trường để không che ảnh chụp.
        let skipWelcome = ProcessInfo.processInfo.environment["STUDIO_NO_WELCOME"] != nil
        if demo == "welcome" || (demo == nil && !model.settings.welcomeDone && !skipWelcome) { showWelcome(model) }
        switch demo {
        case "dashboard": dashboard.show()
        case "cpu": dashboard.show(page: .cpu)
        case "network": dashboard.show(page: .network)
        case "memory": dashboard.show(page: .memory)
        case "journal": dashboard.show(page: .journal)
        case "ai":
            dashboard.show(page: .ai)
            // Chờ trang hỏi xong máy chủ trên localhost rồi đo thử model đầu tiên.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if let first = AIEngine.allCases.flatMap({ model.aiEngines[$0]?.models ?? [] }).first { model.measureAI(first) }
            }
        case "settings": dashboard.show(settings: .menuBar)
        case nil where CommandLine.arguments.contains("--show-dashboard"):
            // `--show-dashboard network`: mở thẳng một trang.
            dashboard.show(page: CommandLine.arguments.last.flatMap(DashboardPage.init(rawValue:)))
        case "general": dashboard.show(settings: .general)
        case "alerts": dashboard.show(settings: .alerts)
        case "quit":
            // Thoát khi bảng Cài đặt đang mở, đúng tình huống tự cập nhật từng bị treo.
            dashboard.show(settings: .update)
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { AppQuit.quit() }
        case "popover": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.statusBar?.showFirstPopover() }
        default: break
        }
    }

    private func showWelcome(_ model: AppModel) {
        let view = WelcomeView { [weak self, weak model] in
            model?.settings.welcomeDone = true
            self?.welcomeWindow?.close()
            self?.welcomeWindow = nil
        }
        let w = NSWindow(contentViewController: NSHostingController(rootView: view.environmentObject(model)))
        w.title = "Chào mừng"
        w.styleMask = [.titled]
        w.isReleasedWhenClosed = false
        w.center()
        welcomeWindow = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    private func showWhatsNew(_ note: WhatsNew) {
        guard whatsNewWindow == nil else { return }
        let view = WhatsNewView(version: note.version, notes: note.notes) { [weak self] in
            self?.whatsNewWindow?.close()
            self?.whatsNewWindow = nil
            self?.model?.whatsNew = nil
        }
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.title = "Có gì mới"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        whatsNewWindow = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) { model?.flushJournal(beforeQuit: true) }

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

    func show(settings tab: SettingsTab? = nil, page: DashboardPage? = nil) {
        if let page { state.page = page }
        if window == nil {
            let host = NSHostingController(rootView: DashboardView(state: state).environmentObject(model))
            let w = NSWindow(contentViewController: host)
            w.title = "Studio Monitor"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(Self.defaultSize)
            w.center()
            w.setFrameAutosaveName("StudioMonitorDashboard")
            window = w
        }
        setVisible(true)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if let tab {
            state.settingsTab = tab
            state.showSettings = true
        }
    }

    /// Cửa sổ đóng thì ngừng quét tiến trình và ngừng hỏi máy chủ AI.
    private func setVisible(_ visible: Bool) {
        model.setProcessViewer(Self.viewerID, active: visible)
        model.setAIPageVisible(visible && state.page == .ai)
    }

    func windowWillClose(_ notification: Notification) {
        setVisible(false)
        // Bỏ hẳn cửa sổ để SwiftUI ngừng vẽ; mở lại sẽ dựng mới đúng vị trí cũ.
        window?.delegate = nil
        let closing = window
        window = nil
        DispatchQueue.main.async { closing?.contentViewController = nil }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        setVisible(false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        setVisible(true)
    }
}
