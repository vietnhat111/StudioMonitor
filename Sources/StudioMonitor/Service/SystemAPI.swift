import StudioCore
import Darwin
import Foundation
import IOKit

/// Các hàm gọi API hệ thống dùng chung (sysctl, IOKit) — một chỗ xử lý.
enum SystemAPI {
    /// Đọc sysctl kiểu số nguyên (4 hoặc 8 byte).
    /// Tải trung bình 1 / 5 / 15 phút; rỗng nếu lỗi.
    static func loadAverage() -> [Double] {
        var values = [Double](repeating: 0, count: 3)
        return getloadavg(&values, 3) == 3 ? values : []
    }

    static func sysctlInt(_ name: String) -> Int? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        switch size {
        case MemoryLayout<Int32>.size:
            var v: Int32 = 0
            guard sysctlbyname(name, &v, &size, nil, 0) == 0 else { return nil }
            return Int(v)
        case MemoryLayout<Int64>.size:
            var v: Int64 = 0
            guard sysctlbyname(name, &v, &size, nil, 0) == 0 else { return nil }
            return Int(v)
        default:
            return nil
        }
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    /// Duyệt mọi IOService khớp tên lớp; tự giải phóng đối tượng.
    static func forEachService(matching className: String, _ body: (io_object_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator)
                == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }
        var service = IOIteratorNext(iterator)
        while service != 0 {
            body(service)
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
    }

    /// Đọc một thuộc tính dạng dictionary của IORegistry.
    static func dictionaryProperty(_ service: io_object_t, _ key: String) -> [String: Any]? {
        guard let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() else { return nil }
        return value as? [String: Any]
    }

    static func number(_ dict: [String: Any], _ key: String) -> Double? {
        (dict[key] as? NSNumber)?.doubleValue
    }

    static func uint64(_ dict: [String: Any], _ key: String) -> UInt64? {
        (dict[key] as? NSNumber)?.uint64Value
    }

    /// Thời gian đơn điệu (giây), không bị ảnh hưởng khi đổi giờ hệ thống.
    static func monotonicSeconds() -> TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }
}
