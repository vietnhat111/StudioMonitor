import Darwin
import Foundation
import StudioCore

/// Đọc cảm biến nhiệt Apple Silicon qua IOHIDEventSystemClient (API riêng của Apple, không cần admin).
/// Các hàm được nạp động bằng dlsym: nếu macOS đổi API thì app vẫn chạy, chỉ hiện "—".
final class ThermalSampler {
    private typealias CreateFn = @convention(c) (CFAllocator?) -> OpaquePointer?
    private typealias SetMatchingFn = @convention(c) (OpaquePointer, CFDictionary) -> Int32
    private typealias CopyServicesFn = @convention(c) (OpaquePointer) -> OpaquePointer?
    private typealias CopyPropertyFn = @convention(c) (OpaquePointer, CFString) -> OpaquePointer?
    private typealias CopyEventFn = @convention(c) (OpaquePointer, Int64, Int32, Int64) -> OpaquePointer?
    private typealias GetFloatFn = @convention(c) (OpaquePointer, Int32) -> Double

    private enum HID {
        static let vendorUsagePage = 0xff00
        static let temperatureUsage = 5
        static let eventTypeTemperature: Int64 = 15
        static var temperatureField: Int32 { Int32(eventTypeTemperature << 16) }
    }

    private struct API {
        let copyEvent: CopyEventFn
        let getFloat: GetFloatFn
    }

    private var api: API?
    private var sensors: [(service: OpaquePointer, name: String)] = []
    private var servicesArray: CFArray? // giữ mảng để các service còn sống
    private var loaded = false

    func sample(cores: CoreTemperatures) -> TemperatureSummary {
        if !loaded { loaded = true; load() }
        guard let api, !sensors.isEmpty else { return TemperatureClassifier.summarize([], cores: cores) }
        var readings: [TemperatureReading] = []
        readings.reserveCapacity(sensors.count)
        for sensor in sensors {
            guard let event = api.copyEvent(sensor.service, HID.eventTypeTemperature, 0, 0) else { continue }
            let value = api.getFloat(event, HID.temperatureField)
            Unmanaged<AnyObject>.fromOpaque(UnsafeRawPointer(event)).release()
            readings.append(TemperatureReading(name: sensor.name, celsius: value))
        }
        return TemperatureClassifier.summarize(readings, cores: cores)
    }

    private func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle = dlopen(nil, RTLD_NOW), let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: type)
    }

    private func load() {
        guard let create = symbol("IOHIDEventSystemClientCreate", as: CreateFn.self),
              let setMatching = symbol("IOHIDEventSystemClientSetMatching", as: SetMatchingFn.self),
              let copyServices = symbol("IOHIDEventSystemClientCopyServices", as: CopyServicesFn.self),
              let copyProperty = symbol("IOHIDServiceClientCopyProperty", as: CopyPropertyFn.self),
              let copyEvent = symbol("IOHIDServiceClientCopyEvent", as: CopyEventFn.self),
              let getFloat = symbol("IOHIDEventGetFloatValue", as: GetFloatFn.self),
              let client = create(kCFAllocatorDefault) else { return }
        // client được giữ suốt vòng đời app (không release) vì các service phụ thuộc vào nó.

        let matching = ["PrimaryUsagePage": HID.vendorUsagePage,
                        "PrimaryUsage": HID.temperatureUsage] as CFDictionary
        _ = setMatching(client, matching)
        guard let arrayPtr = copyServices(client) else { return }
        let array = Unmanaged<CFArray>.fromOpaque(UnsafeRawPointer(arrayPtr)).takeRetainedValue()
        servicesArray = array

        for i in 0..<CFArrayGetCount(array) {
            guard let raw = CFArrayGetValueAtIndex(array, i) else { continue }
            let service = OpaquePointer(raw)
            var name = "Sensor \(i)"
            if let prop = copyProperty(service, "Product" as CFString) {
                let value = Unmanaged<AnyObject>.fromOpaque(UnsafeRawPointer(prop)).takeRetainedValue()
                if let s = value as? String { name = s }
            }
            sensors.append((service, name))
        }
        api = API(copyEvent: copyEvent, getFloat: getFloat)
    }
}
