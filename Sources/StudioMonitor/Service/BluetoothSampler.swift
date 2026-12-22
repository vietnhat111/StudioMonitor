import Foundation
import IOKit
import StudioCore

/// Pin thiết bị Bluetooth từ hai nguồn:
/// - IORegistry (AppleDeviceManagementHIDEventService): Magic Mouse/Keyboard/Trackpad, nhanh, đọc thường xuyên.
/// - `system_profiler SPBluetoothDataType -json`: AirPods, tai nghe, thiết bị khác; chậm nên đọc thưa,
///   chạy trên hàng đợi riêng, kết quả lưu lại để lần lấy mẫu sau dùng.
/// `sample()` chỉ gọi trên hàng đợi lấy mẫu.
final class BluetoothSampler {
    private static let hidEveryTicks = 15            // ~30 giây
    private static let profilerEvery: TimeInterval = 300

    private var tick = Int.max
    private var hidDevices: [BluetoothDevice] = []
    private let profiler = ProfilerFeed(dataType: "SPBluetoothDataType", every: profilerEvery,
                                        parse: BluetoothParser.parseSystemProfiler)

    func sample(time: TimeInterval) -> [BluetoothDevice] {
        if tick >= Self.hidEveryTicks {
            tick = 0
            hidDevices = Self.readHID()
        }
        tick += 1
        return BluetoothParser.merge(primary: hidDevices, secondary: profiler.latest(time: time) ?? [])
    }

    private static func readHID() -> [BluetoothDevice] {
        var devices: [BluetoothDevice] = []
        SystemAPI.forEachService(matching: "AppleDeviceManagementHIDEventService") { service in
            func prop(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard let name = prop("Product") as? String,
                  let percent = BluetoothParser.percent(prop("BatteryPercent")) else { return }
            devices.append(BluetoothDevice(name: name, kind: .guess(minorType: nil, name: name),
                                           levels: [BatteryLevel(label: nil, percent: percent)]))
        }
        return devices
    }
}
