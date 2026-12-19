import AppKit
import StudioCore

/// Vẽ nội dung một ô thành ảnh "template" đơn sắc: macOS tự đổi màu theo thanh menu sáng/tối.
enum MenuBarImageRenderer {
    private enum Layout {
        static let height: CGFloat = 22
        static let padding: CGFloat = 3
        static let gap: CGFloat = 4
        static let barWidth: CGFloat = 2
        static let graphHeight: CGFloat = 15
        static let trackAlpha: CGFloat = 0.18
        static let barAlpha: CGFloat = 0.9
        static let labelAlpha: CGFloat = 0.7
    }

    private static let labelFont = NSFont.systemFont(ofSize: 8.5, weight: .bold)
    private static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private static let twoLineFont = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium)

    static func image(for content: MenuBarContent) -> NSImage {
        let font = content.lines.count > 1 ? twoLineFont : valueFont
        let lines = content.lines.map { attributed($0, font: font, alpha: 1) }
        // Độ rộng theo chuỗi "0" cùng số ký tự để ô không nhảy qua lại khi số thay đổi.
        let textWidth = zip(content.lines, lines).map { text, attr in
            max(attr.size().width, attributed(String(repeating: "0", count: text.count), font: font, alpha: 1).size().width)
        }.max() ?? 0
        let label = content.label.map { attributed($0, font: labelFont, alpha: Layout.labelAlpha) }
        let labelWidth = label?.size().width ?? 0
        let graphWidth = CGFloat(content.graph?.count ?? 0) * Layout.barWidth

        var width = Layout.padding * 2 + ceil(textWidth)
        if label != nil { width += ceil(labelWidth) + Layout.gap }
        if graphWidth > 0 { width += graphWidth + Layout.gap }

        let size = NSSize(width: width, height: Layout.height)
        let image = NSImage(size: size, flipped: false) { _ in
            var x = Layout.padding
            if let label {
                label.draw(at: NSPoint(x: x, y: (Layout.height - label.size().height) / 2))
                x += ceil(labelWidth) + Layout.gap
            }
            if let graph = content.graph, !graph.isEmpty {
                drawGraph(graph, in: NSRect(x: x, y: (Layout.height - Layout.graphHeight) / 2,
                                            width: graphWidth, height: Layout.graphHeight))
                x += graphWidth + Layout.gap
            }
            drawLines(lines, x: x, width: textWidth)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = ([content.label].compactMap { $0 } + content.lines).joined(separator: " ")
        return image
    }

    private static func attributed(_ s: String, font: NSFont, alpha: CGFloat) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [
            .font: font,
            .foregroundColor: NSColor.black.withAlphaComponent(alpha),
        ])
    }

    private static func drawGraph(_ values: [Double], in rect: NSRect) {
        NSColor.black.withAlphaComponent(Layout.trackAlpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
        NSColor.black.withAlphaComponent(Layout.barAlpha).setFill()
        for (i, v) in values.enumerated() where v > 0 {
            let h = max(1, rect.height * CGFloat(v))
            NSBezierPath(rect: NSRect(x: rect.minX + CGFloat(i) * Layout.barWidth, y: rect.minY,
                                      width: Layout.barWidth, height: h)).fill()
        }
    }

    private static func drawLines(_ lines: [NSAttributedString], x: CGFloat, width: CGFloat) {
        let heights = lines.map { $0.size().height }
        let total = heights.reduce(0, +)
        var y = (Layout.height + total) / 2
        for (line, h) in zip(lines, heights) {
            y -= h
            // Căn phải để chữ số thẳng hàng.
            line.draw(at: NSPoint(x: x + width - line.size().width, y: y))
        }
    }
}
