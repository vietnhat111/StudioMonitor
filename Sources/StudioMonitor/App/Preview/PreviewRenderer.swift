import AppKit
import StudioCore
import SwiftUI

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

    private static func renderAll(to dir: URL) {
        let model = AppModel(preview: SampleData.latest, history: SampleData.history, systemInfo: SampleData.info)
        for appearance in [Look.light, Look.dark] {
            for kind in MenuBarItemKind.allCases {
                let view = ItemPopoverView(kind: kind, actions: .none)
                    .environmentObject(model)
                    .background(appearance.popoverBackground)
                render(view, appearance: appearance, to: dir.appendingPathComponent("popover-\(kind.rawValue)-\(appearance.name).png"))
            }
            let dash = DashboardView(state: DashboardState(), scrollable: false)
                .environmentObject(model)
                .frame(width: 1180)
            render(dash, appearance: appearance, to: dir.appendingPathComponent("dashboard-\(appearance.name).png"))
            renderMenuBar(model: model, appearance: appearance, to: dir.appendingPathComponent("menubar-\(appearance.name).png"))
        }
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
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, appearance.scheme))
            renderer.scale = scale
            guard let image = renderer.nsImage else { return }
            write(image, to: url)
        }
    }

    /// Ghép các ô thanh menu (có màu + đơn sắc) thành một dải để xem.
    private static func renderMenuBar(model: AppModel, appearance: Look, to url: URL) {
        let rowHeight: CGFloat = 26
        let gap: CGFloat = 10
        var rows: [[NSImage]] = []
        for colored in [true, false] {
            rows.append(MenuBarItemKind.allCases.map {
                MenuBarImageRenderer.image(for: MenuBarContentBuilder.content(
                    for: $0, snapshot: model.snapshot, history: model.history, showGraph: true), colored: colored)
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
                let y = height - rowHeight * CGFloat(r + 1) + (rowHeight - 22) / 2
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
