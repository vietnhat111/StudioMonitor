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
    private static let profilerTimeout: TimeInterval = 20

    private var tick = Int.max
    private var hidDevices: [BluetoothDevice] = []
    private var lastProfilerRun: TimeInterval = 0
    private let profilerQueue = DispatchQueue(label: "studio.monitor.bluetooth", qos: .background)
    private let lock = NSLock()
    private var profilerDevices: [BluetoothDevice] = []
    private var profilerRunning = false

    func sample(time: TimeInterval) -> [BluetoothDevice] {
        if tick >= Self.hidEveryTicks {
            tick = 0
            hidDevices = Self.readHID()
        }
        tick += 1
        if time - lastProfilerRun >= Self.profilerEvery || lastProfilerRun == 0 {
            lastProfilerRun = time
            startProfiler()
        }
        lock.lock()
        let fromProfiler = profilerDevices
        lock.unlock()
        return BluetoothParser.merge(primary: hidDevices, secondary: fromProfiler)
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

    private func startProfiler() {
        lock.lock()
        if profilerRunning { lock.unlock(); return }
        profilerRunning = true
        lock.unlock()
        profilerQueue.async { [weak self] in
            let devices = Self.runProfiler()
            guard let self else { return }
            self.lock.lock()
            if let devices { self.profilerDevices = devices }
            self.profilerRunning = false
            self.lock.unlock()
        }
    }

    /// nil = không chạy được (giữ kết quả cũ).
    private static func runProfiler() -> [BluetoothDevice]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + profilerTimeout, execute: timer)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timer.cancel()
        guard process.terminationStatus == 0 else { return nil }
        return BluetoothParser.parseSystemProfiler(data)
    }
}
