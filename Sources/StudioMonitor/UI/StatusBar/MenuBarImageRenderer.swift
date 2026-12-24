import AppKit
import StudioCore

/// Vẽ nội dung một ô thanh menu thành ảnh.
/// - Có màu: chữ dùng màu động của hệ thống (tự đổi sáng/tối), biểu đồ theo màu chủ đề.
/// - Đơn sắc: ảnh "template", macOS tự tô màu theo thanh menu.
enum MenuBarImageRenderer {
    private enum Layout {
        static let height: CGFloat = 22
        static let padding: CGFloat = 1
        static let lowerBaseline: CGFloat = 2.5
        static let upperBaseline: CGFloat = 12.5
        static let labelBaseline: CGFloat = 13.5
        static let gap: CGFloat = 4
        static let barWidth: CGFloat = 2
        static let barGap: CGFloat = 1
        static let graphHeight: CGFloat = 14
        static let ringSize: CGFloat = 14
        static let ringLine: CGFloat = 2.6
        static let symbolSize: CGFloat = 12.5
        static let oldestBarAlpha: CGFloat = 0.55
        static let minBarHeight: CGFloat = 2
        static let graphCorner: CGFloat = 2.5
    }

    private static let labelFont = NSFont.systemFont(ofSize: 8.5, weight: .bold)
    private static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
    private static let twoLineFont = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium)

    private struct Colors {
        let text: NSColor
        let label: NSColor
        let accent: NSColor
        let value: NSColor
        let track: NSColor

        init(_ c: MenuBarContent, colored: Bool) {
            if colored {
                text = .labelColor
                // secondaryLabelColor quá mờ trên thanh menu trong suốt (nền ảnh hình nền) → dùng chữ chính, giảm nhẹ.
                label = NSColor.labelColor.withAlphaComponent(0.85)
                // Nhiệt độ luôn theo mức; pin chỉ đổi màu khi yếu; còn lại theo màu chủ đề.
                switch c.kind {
                case .temperature: accent = Palette.level(c.level)
                case .battery where c.level != .normal: accent = Palette.level(c.level)
                default: accent = Palette.accent(c.kind)
                }
                value = c.level == .normal ? .labelColor : Palette.level(c.level)
                track = NSColor.labelColor.withAlphaComponent(0.18)
            } else {
                text = .black
                label = NSColor.black.withAlphaComponent(0.85)
                accent = .black
                value = .black
                track = NSColor.black.withAlphaComponent(0.25)
            }
        }
    }

    private static let stackLabelFont = NSFont.systemFont(ofSize: 8, weight: .medium)
    private static let stackValueFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private static let combinedGap: CGFloat = 11

    /// Gộp nhiều ô thành một ảnh (chế độ "Gộp ô").
    static func combined(_ contents: [MenuBarContent], colored: Bool) -> NSImage {
        // Có ô cần màu thì cả ảnh phải vẽ màu, vì macOS chỉ tự tô được khi toàn ảnh một màu.
        let needsColor = colored && contents.contains { $0.level != .normal || $0.visual != .none }
        let images = contents.map { image(for: $0, colored: colored) }
        let width = images.reduce(0) { $0 + $1.size.width } + combinedGap * CGFloat(max(0, images.count - 1))
        let result = NSImage(size: NSSize(width: max(1, width), height: Layout.height), flipped: false) { _ in
            var x: CGFloat = 0
            for img in images {
                let source = needsColor && img.isTemplate ? tinted(img, .labelColor) : img
                source.draw(in: NSRect(x: x, y: 0, width: img.size.width, height: img.size.height))
                x += img.size.width + combinedGap
            }
            return true
        }
        result.isTemplate = !needsColor
        result.accessibilityDescription = images.compactMap(\.accessibilityDescription).joined(separator: ", ")
        return result
    }

    /// Tô ảnh một màu bằng màu cho trước.
    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }

    /// Hai dòng căn trái: nhãn nhỏ trên số, hoặc hai số (mạng, ổ đĩa). Đặt theo đường chân chữ
    /// để mọi ô thẳng hàng nhau tuyệt đối.
    private static func twoRowImage(for content: MenuBarContent, colored: Bool) -> NSImage {
        let first = content.stacked ? (content.label ?? "") : content.lines[0]
        let second = content.stacked ? (content.lines.first ?? Format.placeholder) : content.lines[1]
        let topFont = content.stacked ? stackLabelFont : twoLineFont
        let bottomFont = content.stacked ? stackValueFont : twoLineFont
        func width(_ s: String, _ font: NSFont) -> CGFloat { attributed(s, font: font, color: .black).size().width }
        let inner = ceil(max(width(first, topFont), width(second, bottomFont), width(content.kind.widthSample, bottomFont)))
        // Không có gì cần tô màu → để macOS tự chọn trắng/đen theo nền thanh menu.
        let template = !colored || content.level == .normal
        let image = NSImage(size: NSSize(width: inner + Layout.padding * 2, height: Layout.height), flipped: false) { _ in
            let colors = Colors(content, colored: !template)
            func draw(_ s: String, _ font: NSFont, _ color: NSColor, baseline: CGFloat) {
                attributed(s, font: font, color: color).draw(at: NSPoint(x: Layout.padding, y: baseline + font.descender))
            }
            draw(first, topFont, content.stacked ? colors.label : colors.value,
                 baseline: content.stacked ? Layout.labelBaseline : Layout.upperBaseline)
            draw(second, bottomFont, colors.value, baseline: Layout.lowerBaseline)
            return true
        }
        image.isTemplate = template
        image.accessibilityDescription = ([content.kind.title] + content.lines).joined(separator: " ")
        return image
    }

    static func image(for content: MenuBarContent, colored: Bool) -> NSImage {
        if content.stacked || content.lines.count == 2 { return twoRowImage(for: content, colored: colored) }
        let font = valueFont
        let measure = Colors(content, colored: colored)
        let lines = content.lines.map { attributed($0, font: font, color: measure.value) }
        // Độ rộng theo chuỗi "0" cùng số ký tự để ô không nhảy qua lại khi số thay đổi.
        let textWidth = ceil(zip(content.lines, lines).map { text, attr in
            max(attr.size().width,
                attributed(String(repeating: "0", count: text.count), font: font, color: measure.text).size().width)
        }.max() ?? 0)
        let labelWidth = ceil(content.label.map { attributed($0, font: labelFont, color: measure.label).size().width } ?? 0)
        let visualWidth = width(of: content.visual)

        var width = Layout.padding * 2 + textWidth
        if content.label != nil { width += labelWidth + Layout.gap }
        if visualWidth > 0 { width += visualWidth + Layout.gap }

        let image = NSImage(size: NSSize(width: width, height: Layout.height), flipped: false) { _ in
            // Dựng màu lúc vẽ để màu động đúng giao diện sáng/tối hiện tại.
            let colors = Colors(content, colored: colored)
            var x = Layout.padding
            if let text = content.label {
                let label = attributed(text, font: labelFont, color: colors.label)
                label.draw(at: NSPoint(x: x, y: (Layout.height - label.size().height) / 2))
                x += labelWidth + Layout.gap
            }
            if visualWidth > 0 {
                drawVisual(content.visual, x: x, width: visualWidth, colors: colors)
                x += visualWidth + Layout.gap
            }
            drawLines(content.lines.map { attributed($0, font: font, color: colors.value) }, x: x, width: textWidth)
            return true
        }
        image.isTemplate = !colored
        image.accessibilityDescription = ([content.kind.title] + content.lines).joined(separator: " ")
        return image
    }

    private static func width(of visual: MenuBarVisual) -> CGFloat {
        switch visual {
        case .none: return 0
        case .bars(let v): return max(0, CGFloat(v.count) * (Layout.barWidth + Layout.barGap) - Layout.barGap)
        case .ring: return Layout.ringSize
        case .symbol: return Layout.symbolSize + 1
        }
    }

    private static func attributed(_ s: String, font: NSFont, color: NSColor) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    }

    private static func drawVisual(_ visual: MenuBarVisual, x: CGFloat, width: CGFloat, colors: Colors) {
        switch visual {
        case .none:
            break
        case .bars(let values):
            let rect = NSRect(x: x, y: (Layout.height - Layout.graphHeight) / 2, width: width, height: Layout.graphHeight)
            // Nền khung biểu đồ: luôn thấy rõ vị trí biểu đồ kể cả khi tải thấp.
            colors.track.withAlphaComponent(colors.track.alphaComponent * 0.6).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: -1, dy: -1), xRadius: Layout.graphCorner,
                         yRadius: Layout.graphCorner).fill()
            let count = max(1, values.count - 1)
            for (i, v) in values.enumerated() where v > 0 {
                // Cột cũ mờ dần, cột mới đậm nhất.
                let alpha = Layout.oldestBarAlpha + (1 - Layout.oldestBarAlpha) * CGFloat(i) / CGFloat(count)
                colors.accent.withAlphaComponent(alpha).setFill()
                let h = max(Layout.minBarHeight, rect.height * CGFloat(v))
                let bar = NSRect(x: rect.minX + CGFloat(i) * (Layout.barWidth + Layout.barGap), y: rect.minY,
                                 width: Layout.barWidth, height: h)
                NSBezierPath(roundedRect: bar, xRadius: 0.8, yRadius: 0.8).fill()
            }
        case .ring(let fraction):
            let inset = Layout.ringLine / 2
            let rect = NSRect(x: x + inset, y: (Layout.height - Layout.ringSize) / 2 + inset,
                              width: Layout.ringSize - Layout.ringLine, height: Layout.ringSize - Layout.ringLine)
            let track = NSBezierPath(ovalIn: rect)
            track.lineWidth = Layout.ringLine
            colors.track.setStroke()
            track.stroke()
            let f = CGFloat(min(1, max(0, fraction)))
            if f > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: NSPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                              startAngle: 90, endAngle: 90 - 360 * f, clockwise: true)
                arc.lineWidth = Layout.ringLine
                arc.lineCapStyle = .round
                colors.accent.setStroke()
                arc.stroke()
            }
        case .symbol(let name):
            let config = NSImage.SymbolConfiguration(pointSize: Layout.symbolSize, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [colors.accent]))
            guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return }
            let s = symbol.size
            let scale = min(1, Layout.symbolSize / max(s.width, s.height, 1))
            let size = NSSize(width: s.width * scale, height: s.height * scale)
            symbol.draw(in: NSRect(x: x + (width - size.width) / 2, y: (Layout.height - size.height) / 2,
                                   width: size.width, height: size.height))
        }
    }

    private static func drawLines(_ lines: [NSAttributedString], x: CGFloat, width: CGFloat) {
        let heights = lines.map { $0.size().height }
        let overlap: CGFloat = lines.count > 1 ? 1.5 : 0 // kéo 2 dòng sát nhau hơn
        let total = heights.reduce(0, +) - overlap * CGFloat(max(0, lines.count - 1))
        var y = (Layout.height + total) / 2
        for (line, h) in zip(lines, heights) {
            y -= h
            // Căn phải để chữ số thẳng hàng.
            line.draw(at: NSPoint(x: x + width - line.size().width, y: y))
            y += overlap
        }
    }
}
