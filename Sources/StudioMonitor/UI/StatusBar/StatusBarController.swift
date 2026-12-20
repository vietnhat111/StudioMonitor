import AppKit
import Combine
import StudioCore
import SwiftUI

/// Quản lý các ô trên thanh menu theo cài đặt; vẽ lại khi có số liệu mới.
final class StatusBarController {
    private let model: AppModel
    private let actions: AppActions
    private var items: [MenuBarItemKind: StatusItemController] = [:]
    private var currentKinds: [MenuBarItemKind] = []
    private var cancellables = Set<AnyCancellable>()
    private var appearanceObserver: NSKeyValueObservation?

    init(model: AppModel, actions: AppActions) {
        self.model = model
        self.actions = actions
        reconcile(model.settings.menuBarKinds)

        model.didUpdate
            .sink { [weak self] in self?.refresh() }
            .store(in: &cancellables)

        // $settings phát trước khi gán → nhận ở vòng lặp sau để đọc giá trị mới.
        model.$settings
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.reconcile(self.model.settings.menuBarKinds)
                self.refresh()
            }
            .store(in: &cancellables)

        // Đổi sáng/tối → vẽ lại ảnh có màu.
        appearanceObserver = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh(force: true) }
        }
    }

    private func reconcile(_ kinds: [MenuBarItemKind]) {
        guard kinds != currentKinds else { return }
        currentKinds = kinds
        items.values.forEach { $0.remove() }
        items.removeAll()
        // Ô tạo sau nằm bên trái ô tạo trước → tạo theo thứ tự ngược để hiển thị đúng thứ tự.
        for kind in kinds.reversed() {
            items[kind] = StatusItemController(kind: kind, model: model, actions: actions)
        }
        refresh()
    }

    private func refresh(force: Bool = false) {
        let s = model.settings
        for (kind, controller) in items {
            controller.update(MenuBarContentBuilder.content(
                for: kind, snapshot: model.snapshot, history: model.history, mode: s.mode(for: kind),
                batteryThreshold: s.lowBatteryPercent),
                colored: s.menuBarColored, force: force)
        }
    }
}

/// Một ô trên thanh menu + popover chi tiết của nó.
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let kind: MenuBarItemKind
    private let model: AppModel
    private let item: NSStatusItem
    private let popover = NSPopover()
    private var last: (content: MenuBarContent, colored: Bool)?

    private var viewerID: String { "popover.\(kind.rawValue)" }

    init(kind: MenuBarItemKind, model: AppModel, actions: AppActions) {
        self.kind = kind
        self.model = model
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        if let button = item.button {
            button.target = self
            button.action = #selector(toggle(_:))
            button.imagePosition = .imageOnly
            button.toolTip = kind.title
        }
        let host = NSHostingController(rootView: ItemPopoverView(kind: kind, actions: actions).environmentObject(model))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    func update(_ content: MenuBarContent, colored: Bool, force: Bool = false) {
        if !force, let last, last.content == content, last.colored == colored { return }
        last = (content, colored)
        item.button?.image = MenuBarImageRenderer.image(for: content, colored: colored)
    }

    func remove() {
        popover.close()
        model.setProcessViewer(viewerID, active: false)
        NSStatusBar.system.removeStatusItem(item)
    }

    @objc private func toggle(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func popoverWillShow(_ notification: Notification) {
        if ItemPopoverView.showsProcesses(kind) { model.setProcessViewer(viewerID, active: true) }
    }

    func popoverDidClose(_ notification: Notification) {
        model.setProcessViewer(viewerID, active: false)
    }
}
