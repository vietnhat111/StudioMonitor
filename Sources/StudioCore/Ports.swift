import Foundation

/// Tốc độ kết nối USB.
public enum USBSpeed {
    /// "Device Speed" của IOUSBHostDevice → Mb/s.
    public static func mbps(deviceSpeed: Int) -> Double? {
        switch deviceSpeed {
        case 0: return 1.5
        case 1: return 12
        case 2: return 480
        case 3: return 5_000
        case 4: return 10_000
        case 5: return 20_000
        default: return nil
        }
    }

    public static let usb2 = 480.0

    /// 480 → "480 Mb/s (USB 2)", 10000 → "10 Gb/s".
    public static func describe(_ mbps: Double?) -> String {
        guard let mbps else { return Format.placeholder }
        let gigabit = mbps >= 1_000
        let v = gigabit ? mbps / 1_000 : mbps
        let text = Format.decimal(v, v == v.rounded() ? 0 : 1) + (gigabit ? " Gb/s" : " Mb/s")
        return mbps == usb2 ? "\(text) (USB 2)" : text
    }
}

public struct USBDevice: Identifiable, Equatable, Sendable {
    public let id: UInt64
    public let name: String
    public let vendor: String?
    public let mbps: Double?
    public let isHub: Bool
    /// Có ổ lưu trữ bên trong (SSD/HDD ngoài, thẻ nhớ, bút nhớ).
    public let isStorage: Bool

    public init(id: UInt64, name: String, vendor: String?, mbps: Double?, isHub: Bool, isStorage: Bool) {
        self.id = id; self.name = name; self.vendor = vendor; self.mbps = mbps
        self.isHub = isHub; self.isStorage = isStorage
    }

    /// Ổ lưu trữ chỉ chạy USB 2 trở xuống: thường do cáp, hub hoặc ổ cũ.
    public var isSlowStorage: Bool { isStorage && (mbps ?? .infinity) <= USBSpeed.usb2 }
}

/// Một cổng Thunderbolt vật lý trên máy.
public struct ThunderboltPort: Identifiable, Equatable, Sendable {
    public let id: String
    public let number: String
    public let isConnected: Bool
    /// Chữ hệ thống báo, vd "Up to 120 Gb/s".
    public let speed: String?
    public let devices: [String]

    public init(id: String, number: String, isConnected: Bool, speed: String?, devices: [String]) {
        self.id = id; self.number = number; self.isConnected = isConnected; self.speed = speed; self.devices = devices
    }

    public var speedText: String {
        speed?.replacingOccurrences(of: "Up to", with: "Tối đa") ?? Format.placeholder
    }
}

public struct PortsSnapshot: Equatable, Sendable {
    public var usb: [USBDevice]
    public var thunderbolt: [ThunderboltPort]
    public init(usb: [USBDevice] = [], thunderbolt: [ThunderboltPort] = []) { self.usb = usb; self.thunderbolt = thunderbolt }

    public var slowStorage: [USBDevice] { usb.filter(\.isSlowStorage) }
}

/// Đọc JSON của `system_profiler SPThunderboltDataType -json`.
public enum ThunderboltParser {
    public static func parse(_ data: Data) -> [ThunderboltPort]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let buses = root["SPThunderboltDataType"] as? [[String: Any]] else { return nil }
        var ports: [ThunderboltPort] = []
        for (i, bus) in buses.enumerated() {
            let devices = names(bus["_items"] as? [[String: Any]] ?? [])
            for key in bus.keys.sorted() where key.hasPrefix("receptacle") {
                guard let tag = bus[key] as? [String: Any] else { continue }
                let status = (tag["receptacle_status_key"] as? String ?? "").lowercased()
                let connected = !devices.isEmpty || (status.contains("connected") && !status.contains("no_devices"))
                let number = tag["receptacle_id_key"] as? String ?? "\(i + 1)"
                ports.append(ThunderboltPort(id: "\(i)-\(key)", number: number, isConnected: connected,
                                             speed: tag["current_speed_key"] as? String, devices: devices))
            }
        }
        return ports.sorted { $0.number.localizedStandardCompare($1.number) == .orderedAscending }
    }

    /// Tên mọi thiết bị trong chuỗi nối tiếp (daisy chain).
    private static func names(_ items: [[String: Any]]) -> [String] {
        items.flatMap { item -> [String] in
            let name = item["device_name_key"] as? String ?? item["_name"] as? String
            return [name].compactMap { $0 } + names(item["_items"] as? [[String: Any]] ?? [])
        }
    }
}
