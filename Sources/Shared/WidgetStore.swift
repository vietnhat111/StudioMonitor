import Foundation
import StudioCore

/// Nơi app ghi và widget đọc dữ liệu. Widget chạy trong sandbox nên phải dùng thư mục nhà thật
/// (không phải thư mục container), được cấp quyền đọc qua entitlement của widget.
enum WidgetStore {
    static let kind = "StudioMonitorWidget"
    static let batteryKind = "StudioMonitorBatteryWidget"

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
        func value(_ i: Int) -> Double? {
            if i > 8 && i < 13 { return nil }  // khoảng trống mẫu (máy ngủ)
            let x = Double(i)
            let slow: Double = 0.14 * sin(x / 6)
            let fast: Double = 0.05 * sin(x / 1.7)
            return 0.22 + slow + fast
        }
        let hist: [Double?] = (0..<WidgetPayload.historySlots).map(value)
        return WidgetPayload(
            updated: Date(), computerName: "Mac Studio", chip: "Apple M5 Max", cpu: 0.27, memory: 0.58,
            memoryUsed: 37_000_000_000, memoryTotal: 64_000_000_000, gpu: 0.41, temperature: 58, power: 46,
            networkIn: 1_250_000, networkOut: 310_000, cpuHistory: hist,
            memoryHistory: hist.map { v -> Double? in v.map { (x: Double) -> Double in 0.52 + x * 0.2 } },
            temperatureHistory: hist.map { v -> Double? in v.map { (x: Double) -> Double in 48 + x * 40 } },
            batteries: [
                Battery(name: "Magic Mouse", kind: BluetoothDeviceKind.mouse.rawValue, percent: 14),
                Battery(name: "AirPods Pro", kind: BluetoothDeviceKind.headphones.rawValue, percent: 79),
                Battery(name: "Magic Keyboard", kind: BluetoothDeviceKind.keyboard.rawValue, percent: 63),
                Battery(name: "Magic Trackpad", kind: BluetoothDeviceKind.trackpad.rawValue, percent: 91),
            ],
            gpuHistory: hist.map { v -> Double? in v.map { (x: Double) -> Double in min(1, x * 1.6) } },
            powerHistory: hist.map { v -> Double? in v.map { (x: Double) -> Double in 25 + x * 90 } },
            networkHistory: hist.map { v -> Double? in v.map { (x: Double) -> Double in x * 4_000_000 } })
    }
}
