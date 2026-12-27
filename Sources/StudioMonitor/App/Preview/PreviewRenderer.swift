import AppKit
import StudioCore
import SwiftUI
import WidgetKit

/// Chụp ảnh giao diện ra PNG để soát trên máy build: `StudioMonitor --render-previews <thư mục>`.
@MainActor
enum PreviewRenderer {
    static let flag = "--render-previews"
    private static let scale: CGFloat = 2

    /// Trả về true nếu đã chạy chế độ chụp ảnh (app sẽ thoát ngay sau đó).
    static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return false }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        renderAll(to: dir)
        return true
    }

    /// Mở cửa sổ thật với số liệu mẫu để máy build chụp màn hình (kính và nút của hệ thống chỉ hiện ở cửa sổ thật):
    /// `StudioMonitor --demo dashboard|cpu|network|memory|journal|ai|settings|popover`.
    static var demo: String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--demo"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func demoModel() -> AppModel {
        let model = AppModel(preview: SampleData.latest, history: SampleData.history, buckets: SampleData.buckets,
                             systemInfo: SampleData.info)
        // Riêng trang AI để trống: nó phải tự hỏi được máy chủ trên localhost.
        model.setPreviewJournal(spikes: SampleData.spikes, usage: SampleData.appUsage, ai: [:], results: [],
                                runaways: SampleData.runaways, network: SampleData.network)
        return model
    }

    private static func renderAll(to dir: URL) {
        let buckets = SampleData.buckets
        let model = AppModel(preview: SampleData.latest, history: SampleData.history, buckets: buckets,
                             systemInfo: SampleData.info)
        model.setPreviewJournal(spikes: SampleData.spikes, usage: SampleData.appUsage,
                                ai: SampleData.aiEngines, results: SampleData.aiResults, runaways: SampleData.runaways, network: SampleData.network)
        let dayModel = AppModel(preview: SampleData.latest, history: SampleData.history, buckets: buckets,
                                systemInfo: SampleData.info,
                                settings: AppSettings(historyRange: HistoryRange.day.rawValue))
        let weekModel = AppModel(preview: SampleData.latest, history: SampleData.history, buckets: buckets,
                                 systemInfo: SampleData.info,
                                 settings: AppSettings(menuBarItems: ["cpu", "gpu", "memory", "temperature", "network",
                                                                      "battery", "power"],
                                                       menuBarModes: ["gpu": "graph", "power": "value"],
                                                       historyRange: HistoryRange.week.rawValue))
        for m in [dayModel, weekModel] {
            m.setPreviewJournal(spikes: [], usage: [:], ai: [:], results: [], runaways: ([], []), network: SampleData.network)
        }
        for (name, m) in [("day", dayModel), ("week", weekModel)] {
            for kind in [MenuBarItemKind.cpu, .network, .temperature] {
                render(ItemPopoverView(kind: kind, actions: .none).environmentObject(m).background(Look.light.popoverBackground),
                       appearance: .light, to: dir.appendingPathComponent("range-\(name)-\(kind.rawValue).png"))
            }
        }
        renderMenuBar(model: weekModel, appearance: .light, to: dir.appendingPathComponent("menubar-custom-light.png"))
        let stackedModel = AppModel(preview: SampleData.latest, history: SampleData.history, buckets: buckets,
                                    systemInfo: SampleData.info,
                                    settings: AppSettings(menuBarItems: ["cpu", "memory", "temperature", "power", "battery", "network"],
                                                          menuBarModes: Dictionary(uniqueKeysWithValues:
                                                              MenuBarItemKind.allCases.map { ($0.rawValue, "full") })))
        renderMenuBar(model: stackedModel, appearance: .light, to: dir.appendingPathComponent("menubar-full-light.png"))
        renderMenuBar(model: stackedModel, appearance: .dark, to: dir.appendingPathComponent("menubar-full-dark.png"))
        for appearance in [Look.light, Look.dark] {
            render(ItemPopoverView(kinds: [.cpu, .memory, .temperature, .network, .battery], actions: .none,
                                   selected: .temperature)
                    .environmentObject(model).background(appearance.popoverBackground),
                   appearance: appearance, to: dir.appendingPathComponent("popover-combined-\(appearance.name).png"))
            let variants: [(String, WidgetLayout)] = [
                ("temp", WidgetLayout(metrics: [.temperature, .power, .network], chart: .temperature, showBattery: false)),
                ("power", WidgetLayout(metrics: [.power, .cpu, .temperature], chart: .power, showBattery: true)),
            ]
            for (name, layout) in variants {
                for (family, w, h) in Self.widgetSizes {
                    render(widgetFrame(StudioWidgetView(payload: .sample, family: family, now: Date(), layout: layout), w, h),
                           appearance: appearance,
                           to: dir.appendingPathComponent("widget-\(name)-\(family.previewName)-\(appearance.name).png"))
                }
            }
            for (family, w, h) in Self.widgetSizes {
                render(widgetFrame(BatteryWidgetView(payload: .sample, family: family, now: Date()), w, h),
                       appearance: appearance,
                       to: dir.appendingPathComponent("widget-battery-\(family.previewName)-\(appearance.name).png"))
            }
        }
        for tab in SettingsTab.allCases {
            render(SettingsView(tab: tab, onClose: {}).environmentObject(weekModel).background(Look.light.popoverBackground),
                   appearance: .light, to: dir.appendingPathComponent("settings-\(tab.rawValue).png"))
        }
        render(ReleaseNotesView(markdown: Self.sampleNotes).padding(20).frame(width: 480)
                .background(Look.light.popoverBackground),
               appearance: .light, to: dir.appendingPathComponent("release-notes.png"))
        render(WhatsNewView(version: "1.3.0", notes: Self.sampleNotes, onClose: {}).background(Look.light.popoverBackground),
               appearance: .light, to: dir.appendingPathComponent("whatsnew.png"))
        for appearance in [Look.light, Look.dark] {
            for (family, w, h) in Self.widgetSizes {
                let view = StudioWidgetView(payload: .sample, family: family, now: Date())
                    .padding(16)
                    .frame(width: w, height: h)
                    .background(WidgetBackground())
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(12)
                render(view, appearance: appearance,
                       to: dir.appendingPathComponent("widget-\(family.previewName)-\(appearance.name).png"))
            }
            let stale = StudioWidgetView(payload: nil, family: .systemMedium, now: Date())
                .padding(16).frame(width: 364, height: 170).background(WidgetBackground())
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).padding(12)
            render(stale, appearance: appearance, to: dir.appendingPathComponent("widget-stale-\(appearance.name).png"))
            for kind in MenuBarItemKind.allCases {
                let view = ItemPopoverView(kind: kind, actions: .none)
                    .environmentObject(model)
                    .background(appearance.popoverBackground)
                render(view, appearance: appearance, to: dir.appendingPathComponent("popover-\(kind.rawValue)-\(appearance.name).png"))
            }
            let pages: [DashboardPage] = appearance.name == "light" ? [.overview, .cpu, .memory, .network, .power, .disk, .temperature, .ports, .all, .journal, .ai]
                : [.overview, .temperature, .journal]
            for page in pages {
                let dash = DashboardView(state: DashboardState(page: page), scrollable: false)
                    .environmentObject(model)
                    .frame(width: 1180)
                let name = page == .overview ? "dashboard" : "dashboard-\(page.rawValue)"
                render(dash, appearance: appearance, to: dir.appendingPathComponent("\(name)-\(appearance.name).png"))
            }
            renderMenuBar(model: model, appearance: appearance, to: dir.appendingPathComponent("menubar-\(appearance.name).png"))
        }
    }

    private static let widgetSizes: [(WidgetFamily, CGFloat, CGFloat)] = [
        (.systemSmall, 170, 170), (.systemMedium, 364, 170), (.systemLarge, 364, 382),
    ]

    private static func widgetFrame<V: View>(_ view: V, _ w: CGFloat, _ h: CGFloat) -> some View {
        view.padding(16)
            .frame(width: w, height: h)
            .background(WidgetBackground())
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(12)
    }

    private struct Look {
        let name: String
        let scheme: ColorScheme
        let nsAppearance: NSAppearance
        let popoverBackground: Color
        let barBackground: NSColor

        static let light = Look(name: "light", scheme: .light, nsAppearance: NSAppearance(named: .aqua)!,
                                popoverBackground: Color(white: 0.965), barBackground: NSColor(white: 0.93, alpha: 1))
        static let dark = Look(name: "dark", scheme: .dark, nsAppearance: NSAppearance(named: .darkAqua)!,
                               popoverBackground: Color(white: 0.17), barBackground: NSColor(white: 0.12, alpha: 1))
    }

    private static func render<V: View>(_ view: V, appearance: Look, to url: URL) {
        appearance.nsAppearance.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, appearance.scheme)
                .environment(\.isStaticRender, true))
            renderer.scale = scale
            // Icon app của macOS 26+ là ảnh HDR, để mặc định thì cả ảnh chụp bị tối đi.
            if #available(macOS 26.0, *) { renderer.allowedDynamicRange = .standard }
            guard let image = renderer.nsImage else { return }
            write(image, to: url)
        }
    }

    /// Ghi chú mẫu: lấy đúng phần 1.3.0 trong CHANGELOG nếu có (đường dẫn qua biến môi trường), không thì đoạn mẫu.
    private static var sampleNotes: String {
        if let path = ProcessInfo.processInfo.environment["STUDIO_CHANGELOG"],
           let text = try? String(contentsOfFile: path, encoding: .utf8) {
            let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
            let section = ReleaseNotes.section(of: version, in: text)
            if !section.isEmpty { return section }
        }
        return "### Mới\n- Lịch sử 1 giờ / 1 ngày / 1 tuần\n  - lưu 7 ngày\n- Pin Bluetooth"
    }

    /// Ghép các ô thanh menu (có màu + đơn sắc) thành một dải để xem.
    private static func renderMenuBar(model: AppModel, appearance: Look, to url: URL) {
        let rowHeight: CGFloat = 30
        let gap: CGFloat = 10
        var rows: [[NSImage]] = []
        for colored in [true, false] {
            rows.append(model.settings.menuBarOrderForEditing.map {
                MenuBarImageRenderer.image(for: MenuBarContentBuilder.content(
                    for: $0, snapshot: model.snapshot, history: model.history, mode: model.settings.mode(for: $0)),
                    colored: colored)
            })
        }
        // Hàng thứ 3: chế độ gộp một ô.
        rows.append([MenuBarImageRenderer.combined(model.settings.menuBarKinds.map {
            MenuBarContentBuilder.content(for: $0, snapshot: model.snapshot, history: model.history,
                                          mode: model.settings.mode(for: $0))
        }, colored: true)])
        // Cỡ nhỏ và lớn để so.
        for size in [MenuBarTextSize.small, .large] {
            rows.append(model.settings.menuBarOrderForEditing.map {
                MenuBarImageRenderer.image(for: MenuBarContentBuilder.content(
                    for: $0, snapshot: model.snapshot, history: model.history, mode: model.settings.mode(for: $0)),
                    colored: true, size: size)
            })
        }
        let width = (rows.map { $0.reduce(0) { $0 + $1.size.width + gap } }.max() ?? 0) + gap
        let height = rowHeight * CGFloat(rows.count)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale),
                                         pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = NSSize(width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        appearance.nsAppearance.performAsCurrentDrawingAppearance {
            appearance.barBackground.setFill()
            NSRect(x: 0, y: 0, width: width, height: height).fill()
            for (r, images) in rows.enumerated() {
                var x = gap
                let y = height - rowHeight * CGFloat(r + 1) + (rowHeight - CGFloat(MenuBarTextSize.imageHeight)) / 2
                for img in images {
                    if img.isTemplate {
                        tinted(img, color: appearance.name == "dark" ? .white : .black)
                            .draw(in: NSRect(x: x, y: y, width: img.size.width, height: img.size.height))
                    } else {
                        img.draw(in: NSRect(x: x, y: y, width: img.size.width, height: img.size.height))
                    }
                    x += img.size.width + gap
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        if let data = rep.representation(using: .png, properties: [:]) { try? data.write(to: url) }
    }

    /// Mô phỏng cách macOS tô ảnh template trên thanh menu.
    private static func tinted(_ image: NSImage, color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }

    private static func write(_ image: NSImage, to url: URL) {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}

private extension WidgetFamily {
    var previewName: String {
        switch self {
        case .systemSmall: return "small"
        case .systemMedium: return "medium"
        default: return "large"
        }
    }
}
