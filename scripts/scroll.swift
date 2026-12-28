// Cuộn nội dung cửa sổ trên máy build: đưa chuột vào vùng nội dung rồi gửi sự kiện cuộn.
// Cách dùng: swift scroll.swift <số giây> <tổng số điểm cuộn xuống còn lại sau cùng>
import AppKit

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "5") ?? 5
let rest = Int32(CommandLine.arguments.dropFirst(2).first ?? "300") ?? 300
guard let frame = NSScreen.main?.frame else { exit(1) }
let point = CGPoint(x: frame.midX + 150, y: frame.midY)
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(300_000)

func scroll(_ pixels: Int32) {
    CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: pixels, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
}
// Cuộn xuống rồi lên liên tục như người dùng lướt trang.
let end = Date().addingTimeInterval(seconds)
var step = 0
while Date() < end {
    scroll(step % 60 < 30 ? -24 : 24)
    step += 1
    usleep(16_000)
}
scroll(600)
usleep(200_000)
scroll(-rest)
usleep(500_000)
print("đã cuộn \(step) lần")
