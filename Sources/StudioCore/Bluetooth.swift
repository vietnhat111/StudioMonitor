import Foundation

public enum BluetoothDeviceKind: String, Sendable {
    case mouse, keyboard, trackpad, headphones, gamepad, other

    public var symbol: String {
        switch self {
        case .mouse: return "magicmouse.fill"
        case .keyboard: return "keyboard.fill"
        case .trackpad: return "rectangle.and.hand.point.up.left.fill"
        case .headphones: return "airpodspro"
        case .gamepad: return "gamecontroller.fill"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }

    /// Đoán loại thiết bị từ loại phụ của hệ thống hoặc tên.
    public static func guess(minorType: String?, name: String) -> BluetoothDeviceKind {
        let text = ((minorType ?? "") + " " + name).lowercased()
        if text.contains("trackpad") { return .trackpad }
        if text.contains("mouse") || text.contains("chuột") { return .mouse }
        if text.contains("keyboard") || text.contains("bàn phím") { return .keyboard }
        if text.contains("headphone") || text.contains("headset") || text.contains("airpods")
            || text.contains("buds") || text.contains("beats") || text.contains("speaker") { return .headphones }
        if text.contains("gamepad") || text.contains("controller") { return .gamepad }
        return .other
    }
}

public struct BatteryLevel: Equatable, Sendable {
    public let label: String?   // nil = pin chính; "Trái", "Phải", "Hộp sạc"
    public let percent: Int
    public init(label: String?, percent: Int) { self.label = label; self.percent = percent }
}

public struct BluetoothDevice: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let kind: BluetoothDeviceKind
    public let levels: [BatteryLevel]

    public init(name: String, kind: BluetoothDeviceKind, levels: [BatteryLevel]) {
        self.name = name; self.kind = kind; self.levels = levels
    }

    public var lowest: Int? { levels.map(\.percent).min() }
}

public enum BluetoothParser {
    /// "80%" / "80" → 80; ngoài 0…100 → nil.
    public static func percent(_ raw: Any?) -> Int? {
        let value: Int?
        if let n = raw as? NSNumber { value = n.intValue }
        else if let s = raw as? String { value = Int(s.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) }
        else { value = nil }
        guard let v = value, (0...100).contains(v) else { return nil }
        return v
    }

    private static let batteryKeys: [(key: String, label: String?)] = [
        ("device_batteryLevelMain", nil),
        ("device_batteryLevel", nil),
        ("device_batteryLevelLeft", "Trái"),
        ("device_batteryLevelRight", "Phải"),
        ("device_batteryLevelCase", "Hộp sạc"),
    ]

    /// Đọc JSON của `system_profiler SPBluetoothDataType -json`. Chỉ lấy thiết bị đang kết nối có pin.
    public static func parseSystemProfiler(_ data: Data) -> [BluetoothDevice] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        var devices: [BluetoothDevice] = []
        for section in sections {
            guard let connected = section["device_connected"] as? [[String: Any]] else { continue }
            for entry in connected {
                for (name, value) in entry {
                    guard let props = value as? [String: Any] else { continue }
                    let levels = batteryKeys.compactMap { k in percent(props[k.key]).map { BatteryLevel(label: k.label, percent: $0) } }
                    guard !levels.isEmpty else { continue }
                    devices.append(BluetoothDevice(
                        name: name,
                        kind: .guess(minorType: props["device_minorType"] as? String, name: name),
                        levels: levels))
                }
            }
        }
        return devices.sorted { $0.name < $1.name }
    }

    /// Gộp hai nguồn theo tên; nguồn `primary` (đọc trực tiếp, mới hơn) được ưu tiên.
    public static func merge(primary: [BluetoothDevice], secondary: [BluetoothDevice]) -> [BluetoothDevice] {
        var byName: [String: BluetoothDevice] = [:]
        for d in secondary { byName[d.name] = d }
        for d in primary { byName[d.name] = d }
        return byName.values.sorted { ($0.lowest ?? 101, $0.name) < ($1.lowest ?? 101, $1.name) }
    }
}

/// Báo pin yếu mỗi thiết bị một lần; chỉ báo lại khi đã sạc lên trên ngưỡng + độ trễ.
public struct LowBatteryWatcher: Sendable {
    public static let hysteresis = 5
    private var notified = Set<String>()

    public init() {}

    private static func key(_ d: BluetoothDevice, _ l: BatteryLevel) -> String { d.name + "|" + (l.label ?? "") }

    /// Trả về các thiết bị vừa xuống dưới ngưỡng (kèm mức thấp nhất). Bỏ qua hộp sạc AirPods.
    public mutating func evaluate(_ devices: [BluetoothDevice], threshold: Int) -> [(device: BluetoothDevice, percent: Int)] {
        var fired: [(BluetoothDevice, Int)] = []
        for d in devices {
            for l in d.levels where l.label != "Hộp sạc" {
                let k = Self.key(d, l)
                if l.percent <= threshold {
                    if notified.insert(k).inserted { fired.append((d, l.percent)) }
                } else if l.percent > threshold + Self.hysteresis {
                    notified.remove(k)
                }
            }
        }
        return fired
    }
}
