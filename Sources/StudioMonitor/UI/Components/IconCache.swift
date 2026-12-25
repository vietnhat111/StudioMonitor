import AppKit

/// Icon app đã thu nhỏ, đọc một lần rồi dùng lại. Lấy icon từ hệ thống mỗi lần vẽ rất tốn CPU. Dùng trên main thread.
enum IconCache {
    private static var images: [String: NSImage] = [:]
    /// Điểm ảnh của bản thu nhỏ (đủ nét cho ô 18pt trên màn hình Retina).
    private static let pixels = 40
    private static let maxEntries = 200

    static func icon(path: String) -> NSImage? {
        if let cached = images[path] { return cached }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let source = NSWorkspace.shared.icon(forFile: path)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return source }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        source.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: pixels / 2, height: pixels / 2))
        image.addRepresentation(rep)
        if images.count >= maxEntries { images.removeAll() }
        images[path] = image
        return image
    }
}
