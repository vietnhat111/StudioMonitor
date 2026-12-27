// Đặt hình nền đen trên máy build, để thử chữ thanh menu trên nền tối.
import AppKit

let size = NSSize(width: 64, height: 64)
let image = NSImage(size: size, flipped: false) { rect in
    NSColor(red: 0.12, green: 0.16, blue: 0.3, alpha: 1).setFill()
    rect.fill()
    return true
}
let url = FileManager.default.temporaryDirectory.appendingPathComponent("studio-dark-desktop.png")
if let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
    try png.write(to: url)
    for screen in NSScreen.screens { try NSWorkspace.shared.setDesktopImageURL(url, for: screen) }
    print("đã đổi hình nền tối")
}
