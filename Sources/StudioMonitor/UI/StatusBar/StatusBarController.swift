import AppKit
import Combine
import StudioCore
import SwiftUI

/// Quản lý các ô trên thanh menu theo cài đặt (từng ô riêng hoặc gộp một ô); vẽ lại khi có số liệu mới.
final class StatusBarController {
    private let model: AppModel
    private let actions: AppActions
    /// Mỗi phần tử là một ô trên thanh menu; ô gộp chứa nhiều chỉ số.
    private var items: [StatusItemController] = []
    private var currentLayout: [[MenuBarItemKind]] = []
    private var cancellables = Set<AnyCancellable>()
    private var appearanceObserver: NSKeyValueObservation?

    init(model: AppModel, actions: AppActions) {
        self.model = model
        self.actions = actions
        reconcile()

        model.didUpdate
            .sink { [weak self] in self?.refresh() }
            .store(in: &cancellables)

        // $settings phát trước khi gán → nhận ở vòng lặp sau để đọc giá trị mới.
        model.$settings
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.reconcile()
                self?.refresh()
            }
            .store(in: &cancellables)

        // Đổi sáng/tối → vẽ lại ảnh có màu.
        appearanceObserver = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh(force: true) }
        }
    }

    /// Mở bảng chi tiết của ô đầu tiên (chụp ảnh thử giao diện).
    func showFirstPopover() { items.last?.show() }

    /// Bố cục mong muốn: gộp → một nhóm chứa mọi ô; không gộp → mỗi ô một nhóm.
    private var desiredLayout: [[MenuBarItemKind]] {
        let kinds = model.settings.menuBarKinds
        return model.settings.menuBarCombined ? [kinds] : kinds.map { [$0] }
    }

    private func reconcile() {
        let layout = desiredLayout
        guard layout != currentLayout else { return }
        currentLayout = layout
        items.forEach { $0.remove() }
        // Ô tạo sau nằm bên trái ô tạo trước → tạo theo thứ tự ngược để hiển thị đúng thứ tự.
        items = layout.reversed().map { StatusItemController(kinds: $0, model: model, actions: actions) }
        refresh()
    }

    private func refresh(force: Bool = false) {
        let s = model.settings
        for item in items {
            let contents = item.kinds.map {
                MenuBarContentBuilder.content(for: $0, snapshot: model.snapshot, history: model.history,
                                              mode: s.mode(for: $0), batteryThreshold: s.lowBatteryPercent,
                                              temperature: s.temperatureSource)
            }
            item.update(contents, colored: s.menuBarColored, size: s.textSize, force: force)
        }
    }
}

/// Một ô trên thanh menu + popover chi tiết của nó.
final class StatusItemController: NSObject, NSPopoverDelegate {
    let kinds: [MenuBarItemKind]
    private let model: AppModel
    private let actions: AppActions
    private let item: NSStatusItem
    private let popover = NSPopover()
    /// Nền thanh menu đổi sáng/tối theo hình nền, độc lập với giao diện của app.
    private var appearanceObserver: NSKeyValueObservation?
    private var last: (contents: [MenuBarContent], colored: Bool, size: MenuBarTextSize)?
    /// Nền sáng hay tối lúc vẽ ảnh gần nhất.
    private var drawnDark: Bool?

    private var viewerID: String { "popover." + kinds.map(\.rawValue).joined(separator: "+") }

    init(kinds: [MenuBarItemKind], model: AppModel, actions: AppActions) {
        self.kinds = kinds
        self.model = model
        self.actions = actions
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        if let button = item.button {
            button.target = self
            button.action = #selector(toggle(_:))
            button.imagePosition = .imageOnly
            button.toolTip = kinds.map(\.title).joined(separator: " · ")
            // macOS có thể báo "đổi giao diện" ngay sau mỗi lần gán ảnh. Chỉ vẽ lại khi sáng/tối đổi thật,
            // nếu không sẽ thành vòng lặp vẽ không dứt.
            appearanceObserver = button.observe(\.effectiveAppearance) { [weak self] _, _ in
                DispatchQueue.main.async {
                    guard let self, let button = self.item.button,
                          MenuBarImageRenderer.isDark(button.effectiveAppearance) != self.drawnDark else { return }
                    self.redraw()
                }
            }
        }
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    func update(_ contents: [MenuBarContent], colored: Bool, size: MenuBarTextSize, force: Bool = false) {
        if !force, let last, last.contents == contents, last.colored == colored, last.size == size { return }
        last = (contents, colored, size)
        redraw()
    }

    private func redraw() {
        guard let (contents, colored, size) = last, let button = item.button else { return }
        drawnDark = MenuBarImageRenderer.isDark(button.effectiveAppearance)
        EventCounter.menuBarRedraws.add()
        button.image = contents.count == 1
            ? MenuBarImageRenderer.image(for: contents[0], colored: colored, size: size)
            : MenuBarImageRenderer.combined(contents, colored: colored, size: size)
    }

    func remove() {
        popover.close()
        model.setProcessViewer(viewerID, active: false)
        NSStatusBar.system.removeStatusItem(item)
    }

    func show() { if let button = item.button, !popover.isShown { toggle(button) } }

    @objc private func toggle(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController = makeContent()
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func popoverWillShow(_ notification: Notification) {
        if kinds.contains(where: ItemPopoverView.showsProcesses) { model.setProcessViewer(viewerID, active: true) }
    }

    /// Dựng nội dung lúc mở, bỏ lúc đóng: để sẵn thì SwiftUI vẫn vẽ lại mỗi lần có số liệu dù không ai xem.
    private func makeContent() -> NSViewController {
        let host = NSHostingController(rootView: ItemPopoverView(kinds: kinds, actions: actions).environmentObject(model))
        host.sizingOptions = [.preferredContentSize]
        return host
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
        model.setProcessViewer(viewerID, active: false)
    }
}
