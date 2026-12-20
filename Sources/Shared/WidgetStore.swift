import Foundation
import StudioCore

/// Nơi app ghi và widget đọc dữ liệu. Widget chạy trong sandbox nên phải dùng thư mục nhà thật
/// (không phải thư mục container), được cấp quyền đọc qua entitlement của widget.
enum WidgetStore {
    static let kind = "StudioMonitorWidget"

    static var realHome: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { return String(cString: dir) }
        return NSHomeDirectory()
    }

    static var fileURL: URL {
        URL(fileURLWithPath: realHome)
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent(WidgetPayload.folderName, isDirectory: true)
            .appendingPathComponent(WidgetPayload.fileName)
    }

    static func read() -> WidgetPayload? {
        WidgetPayload.decode(try? Data(contentsOf: fileURL))
    }
}

/// Dữ liệu mẫu cho ảnh xem trước trong thư viện widget và ảnh chụp giao diện.
extension WidgetPayload {
    static var sample: WidgetPayload {
        let hist: [Double?] = (0..<WidgetPayload.historySlots).map { i in
            i > 8 && i < 13 ? nil : 0.22 + 0.14 * sin(Double(i) / 6) + 0.05 * sin(Double(i) / 1.7)
        }
        return WidgetPayload(
            updated: Date(), computerName: "Mac Studio", chip: "Apple M5 Max", cpu: 0.27, memory: 0.58,
            memoryUsed: 37_000_000_000, memoryTotal: 64_000_000_000, gpu: 0.41, temperature: 58, power: 46,
            networkIn: 1_250_000, networkOut: 310_000, cpuHistory: hist,
            memoryHistory: hist.map { $0.map { 0.52 + $0 * 0.2 } },
            temperatureHistory: hist.map { $0.map { 48 + $0 * 40 } },
            batteries: [
                Battery(name: "Magic Mouse", kind: BluetoothDeviceKind.mouse.rawValue, percent: 14),
                Battery(name: "AirPods Pro", kind: BluetoothDeviceKind.headphones.rawValue, percent: 79),
                Battery(name: "Magic Keyboard", kind: BluetoothDeviceKind.keyboard.rawValue, percent: 63),
            ])
    }
}
