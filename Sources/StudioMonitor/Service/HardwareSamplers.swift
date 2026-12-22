import Darwin
import Foundation
import IOKit
import StudioCore

/// Mức áp lực nhiệt của macOS qua thông báo Darwin; đọc rất nhẹ, không cần quyền admin.
/// Chỉ dùng trên hàng đợi lấy mẫu.
final class ThermalPressureSampler {
    private static let key = "com.apple.system.thermalpressurelevel"
    private var token: Int32 = 0
    private let registered: Bool

    init() {
        registered = notify_register_check(Self.key, &token) == UInt32(NOTIFY_STATUS_OK)
    }

    deinit {
        if registered { notify_cancel(token) }
    }

    func sample() -> ThermalPressure? {
        var state: UInt64 = 0
        guard registered, notify_get_state(token, &state) == UInt32(NOTIFY_STATUS_OK) else { return nil }
        return ThermalPressure(state: state)
    }
}

/// SMART của SSD gắn trong máy. Không đọc ổ ngoài để khỏi đánh thức ổ đang ngủ.
/// Chỉ dùng trên hàng đợi lấy mẫu.
final class SSDHealthSampler {
    private static let every: TimeInterval = 600
    private var last: (time: TimeInterval, health: SSDHealth?)?

    func sample(time: TimeInterval) -> SSDHealth? {
        if let last, time - last.time < Self.every { return last.health }
        let health = Self.read()
        last = (time, health)
        return health
    }

    static func read() -> SSDHealth? {
        var result: SSDHealth?
        SystemAPI.forEachService(matching: "IOBlockStorageDevice") { service in
            guard result == nil,
                  IORegistryEntryCreateCFProperty(service, "NVMe SMART Capable" as CFString, kCFAllocatorDefault, 0)?
                      .takeRetainedValue() as? Bool == true,
                  let link = SystemAPI.dictionaryProperty(service, "Protocol Characteristics"),
                  link["Physical Interconnect Location"] as? String == "Internal" else { return }
            let device = SystemAPI.dictionaryProperty(service, "Device Characteristics")
            let name = (device?["Product Name"] as? String)?.trimmingCharacters(in: .whitespaces)
            var log = [UInt8](repeating: 0, count: SSDHealth.logSize)
            guard SMReadNVMeSMART(service, &log) == kIOReturnSuccess else { return }
            result = SSDHealth(name: name ?? "SSD trong máy", log: log)
        }
        return result
    }
}

/// Thiết bị USB (IORegistry, nhanh) và cổng Thunderbolt (system_profiler, đọc thưa).
/// `sample` chỉ dùng trên hàng đợi lấy mẫu.
final class PortsSampler {
    private static let usbEvery: TimeInterval = 10
    private static let thunderboltEvery: TimeInterval = 600
    private static let hubClass = 9

    private var usb: [USBDevice] = []
    private var lastUSB: TimeInterval?
    private let thunderbolt = ProfilerFeed(dataType: "SPThunderboltDataType", every: thunderboltEvery,
                                           parse: ThunderboltParser.parse)

    func sample(time: TimeInterval) -> PortsSnapshot {
        if lastUSB.map({ time - $0 >= Self.usbEvery }) ?? true {
            lastUSB = time
            let fresh = Self.readUSB()
            // Vừa cắm/rút thiết bị → đọc lại luôn cổng Thunderbolt.
            if fresh.map(\.id) != usb.map(\.id) { thunderbolt.invalidate() }
            usb = fresh
        }
        return PortsSnapshot(usb: usb, thunderbolt: thunderbolt.latest(time: time) ?? [])
    }

    func refresh() {
        lastUSB = nil
        thunderbolt.invalidate()
    }

    static func readUSB() -> [USBDevice] {
        var devices: [USBDevice] = []
        SystemAPI.forEachService(matching: "IOUSBHostDevice") { service in
            func prop(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &id)
            let vendor = prop("USB Vendor Name") as? String
            guard let name = prop("USB Product Name") as? String ?? vendor else { return }
            let linkBits = (prop("UsbLinkSpeed") as? NSNumber)?.doubleValue
            let mbps = linkBits.map { $0 / 1e6 }
                ?? (prop("Device Speed") as? NSNumber).flatMap { USBSpeed.mbps(deviceSpeed: $0.intValue) }
            let isHub = (prop("bDeviceClass") as? NSNumber)?.intValue == hubClass
            // Hub chứa cả thiết bị phía sau nên không xét ổ lưu trữ cho hub.
            devices.append(USBDevice(id: id, name: name.trimmingCharacters(in: .whitespaces),
                                     vendor: vendor?.trimmingCharacters(in: .whitespaces), mbps: mbps, isHub: isHub,
                                     isStorage: !isHub && hasMedia(service)))
        }
        return devices.sorted { ($0.isHub ? 1 : 0, $0.name, $0.id) < ($1.isHub ? 1 : 0, $1.name, $1.id) }
    }

    private static func hasMedia(_ service: io_object_t) -> Bool {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(service, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively),
                                            &iterator) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(iterator) }
        var found = false
        while true {
            let child = IOIteratorNext(iterator)
            guard child != 0 else { break }
            if IOObjectConformsTo(child, "IOMedia") != 0 { found = true }
            IOObjectRelease(child)
            if found { break }
        }
        return found
    }
}
