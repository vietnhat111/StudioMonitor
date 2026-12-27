import Foundation

/// Các ô có thể đặt trên thanh menu.
public enum MenuBarItemKind: String, CaseIterable, Identifiable, Sendable {
    case cpu, gpu, memory, temperature, network, disk, storage, fan, power, battery

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "Bộ nhớ"
        case .temperature: return "Nhiệt độ"
        case .network: return "Mạng"
        case .disk: return "Ổ đĩa"
        case .storage: return "Dung lượng SSD"
        case .fan: return "Quạt"
        case .power: return "Công suất"
        case .battery: return "Pin Bluetooth"
        }
    }

    public var systemImage: String {
        switch self {
        case .cpu: return "cpu"
        case .gpu: return "square.stack.3d.up"
        case .memory: return "memorychip"
        case .temperature: return "thermometer.medium"
        case .network: return "network"
        case .disk: return "internaldrive"
        case .storage: return "chart.pie"
        case .fan: return "fan"
        case .power: return "bolt.fill"
        case .battery: return "battery.75percent"
        }
    }

    /// Nhãn chữ nhỏ cạnh số (chỉ cho ô có nhãn).
    public var shortLabel: String? {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "RAM"
        case .storage: return "SSD"
        default: return nil
        }
    }

    /// Nhãn nhỏ phía trên số, dùng cho kiểu "Hai dòng".
    public var stackLabel: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "RAM"
        case .temperature: return "Nhiệt"
        case .network: return "Mạng"
        case .disk: return "Đĩa"
        case .storage: return "SSD"
        case .fan: return "Quạt"
        case .power: return "Điện"
        case .battery: return "Pin"
        }
    }

    /// Các kiểu hiển thị ô này hỗ trợ.
    public var supportedModes: [MenuBarDisplayMode] {
        switch self {
        case .cpu, .gpu, .memory: return [.stacked, .full, .graphValue, .value, .graph]
        case .temperature, .storage, .fan, .power, .battery: return [.stacked, .full, .value, .graph]
        case .network, .disk: return [.full, .value]
        }
    }

    /// Chuỗi mẫu để giữ chỗ, cho ô không co giãn khi số đổi giữa 1 và 2 chữ số.
    public var widthSample: String {
        switch self {
        case .cpu, .gpu, .memory, .storage, .battery: return "00%"
        case .temperature: return "00°"
        case .network, .disk: return "↓ 000K"
        case .fan: return "0000"
        case .power: return "00 W"
        }
    }

    public static let defaultItems: [MenuBarItemKind] = [.cpu, .memory, .temperature, .network]

    /// Đọc danh sách từ chuỗi lưu trữ: giữ thứ tự người dùng, bỏ giá trị lạ và trùng.
    public static func parse(_ raw: [String]) -> [MenuBarItemKind] {
        var seen = Set<MenuBarItemKind>()
        return raw.compactMap(MenuBarItemKind.init(rawValue:)).filter { seen.insert($0).inserted }
    }
}

/// Kiểu hiển thị của một ô.
public enum MenuBarDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case stacked     // nhãn nhỏ phía trên số (mặc định)
    case full        // nhãn + hình + số
    case graphValue  // hình + số (không nhãn)
    case value       // chỉ số
    case graph       // chỉ hình

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .full: return "Đầy đủ"
        case .graphValue: return "Hình + số"
        case .value: return "Chỉ có số"
        case .graph: return "Chỉ có hình"
        case .stacked: return "Hai dòng"
        }
    }
}

/// Cỡ chữ trên thanh menu (điểm).
public enum MenuBarTextSize: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .small: return "Nhỏ"
        case .medium: return "Vừa"
        case .large: return "Lớn"
        }
    }

    /// Chiều cao ảnh vẽ mỗi ô; chữ nằm giữa nên thanh menu thấp hơn cũng chỉ cắt phần trống.
    public static let imageHeight = 26.0

    /// Nhãn nhỏ phía trên số.
    public var label: Double { [.small: 8, .medium: 9, .large: 9.5][self]! }
    /// Số dưới nhãn, và số của kiểu một dòng.
    public var value: Double { [.small: 12, .medium: 14, .large: 15.5][self]! }
    /// Hai dòng số ngang nhau (mạng, ổ đĩa).
    public var pair: Double { [.small: 9.5, .medium: 10.5, .large: 11.5][self]! }
    /// Khe giữa hai dòng, tính từ chân chữ dòng trên tới đỉnh số dòng dưới.
    /// Đủ rộng để dấu nặng (chữ "Nhiệt") không chạm số bên dưới.
    public var rowGap: Double { self == .small ? 4 : 5 }
}

/// Phần hình bên cạnh chữ trong ô.
public enum MenuBarVisual: Equatable, Sendable {
    case none
    case bars([Double])      // lịch sử 0…1
    case ring(Double)        // 0…1
    case symbol(String)      // tên SF Symbol
}

/// Nội dung vẽ cho một ô.
public struct MenuBarContent: Equatable, Sendable {
    public let kind: MenuBarItemKind
    public let label: String?
    public let lines: [String]
    public let visual: MenuBarVisual
    public let level: UsageLevel
    /// true: `label` vẽ thành dòng nhỏ phía trên số.
    public let stacked: Bool

    public init(kind: MenuBarItemKind, label: String?, lines: [String], visual: MenuBarVisual,
                level: UsageLevel = .normal, stacked: Bool = false) {
        self.kind = kind; self.label = label; self.lines = lines; self.visual = visual; self.level = level
        self.stacked = stacked
    }
}

public enum Sparkline {
    public static let barCount = 12

    /// Lấy `count` giá trị cuối, kẹp 0…1; thiếu thì đệm 0 phía trước.
    public static func tail(_ values: [Double], count: Int = barCount) -> [Double] {
        guard count > 0 else { return [] }
        let last = values.suffix(count).map { $0.isFinite ? min(1, max(0, $0)) : 0 }
        return Array(repeating: 0, count: count - last.count) + last
    }
}

public enum MenuBarContentBuilder {
    /// Mức pin → mức cảnh báo (pin thấp là xấu, ngược với tải).
    public static func batteryLevel(_ percent: Int?, threshold: Int) -> UsageLevel {
        guard let p = percent else { return .normal }
        if p <= threshold { return .critical }
        if p <= threshold * 2 { return .warning }
        return .normal
    }

    public static func batterySymbol(_ percent: Int?) -> String {
        guard let p = percent else { return "battery.0percent" }
        switch p {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    public static func content(for kind: MenuBarItemKind, snapshot s: MetricsSnapshot?,
                               history: [HistoryPoint], mode: MenuBarDisplayMode,
                               batteryThreshold: Int = MonitorDefaults.lowBatteryPercent,
                               temperature: TemperatureSource = .hottest) -> MenuBarContent {
        let base = rawContent(for: kind, snapshot: s, history: history, batteryThreshold: batteryThreshold,
                              temperature: temperature)
        return apply(mode, to: base, kind: kind)
    }

    /// Áp kiểu hiển thị: bỏ nhãn / hình / chữ. Không bao giờ để ô trống.
    static func apply(_ mode: MenuBarDisplayMode, to c: MenuBarContent, kind: MenuBarItemKind) -> MenuBarContent {
        let effective = kind.supportedModes.contains(mode) ? mode : .full
        switch effective {
        case .full:
            return c
        case .graphValue:
            return MenuBarContent(kind: kind, label: nil, lines: c.lines, visual: c.visual, level: c.level)
        case .value:
            return MenuBarContent(kind: kind, label: kind.shortLabel, lines: c.lines, visual: .none, level: c.level)
        case .graph:
            if c.visual == .none { return c }
            return MenuBarContent(kind: kind, label: nil, lines: [], visual: c.visual, level: c.level)
        case .stacked:
            return MenuBarContent(kind: kind, label: kind.stackLabel, lines: c.lines.prefix(1).map(compact), visual: .none,
                                  level: c.level, stacked: true)
        }
    }

    /// Bỏ đơn vị đã rõ nghĩa nhờ nhãn: "28°C" → "28°", "1210 rpm" → "1210".
    static func compact(_ text: String) -> String {
        text.replacingOccurrences(of: "°C", with: "°").replacingOccurrences(of: " rpm", with: "")
    }

    static func rawContent(for kind: MenuBarItemKind, snapshot s: MetricsSnapshot?,
                           history: [HistoryPoint], batteryThreshold: Int,
                           temperature: TemperatureSource) -> MenuBarContent {
        guard let s else {
            return MenuBarContent(kind: kind, label: kind.shortLabel, lines: [Format.placeholder], visual: .none)
        }
        func bars(_ f: (HistoryPoint) -> Double?) -> MenuBarVisual {
            .bars(Sparkline.tail(history.map { f($0) ?? 0 }))
        }
        switch kind {
        case .cpu:
            return MenuBarContent(kind: kind, label: "CPU", lines: [Format.percentRounded(s.cpuTotal)],
                                  visual: bars { $0.cpu }, level: .forFraction(s.cpuTotal))
        case .gpu:
            let v = s.gpu?.device
            return MenuBarContent(kind: kind, label: "GPU", lines: [v.map(Format.percentRounded) ?? Format.placeholder],
                                  visual: bars { $0.gpu }, level: .forFraction(v ?? 0))
        case .memory:
            let f = s.memory.fraction
            return MenuBarContent(kind: kind, label: "RAM", lines: [Format.percentRounded(f)],
                                  visual: .ring(f), level: .forMemory(f))
        case .temperature:
            let t = temperature.value(s.temperatures)
            return MenuBarContent(kind: kind, label: nil, lines: [Format.celsius(t)],
                                  visual: .symbol(kind.systemImage), level: .forCelsius(t))
        case .network:
            return MenuBarContent(kind: kind, label: nil,
                                  lines: ["↑ " + Format.compactRate(s.network.outPerSecond),
                                          "↓ " + Format.compactRate(s.network.inPerSecond)], visual: .none)
        case .disk:
            return MenuBarContent(kind: kind, label: nil,
                                  lines: ["R " + Format.compactRate(s.disk.inPerSecond),
                                          "W " + Format.compactRate(s.disk.outPerSecond)], visual: .none)
        case .storage:
            let used = s.diskSpace?.usedFraction
            return MenuBarContent(kind: kind, label: kind.shortLabel,
                                  lines: [used.map(Format.percentRounded) ?? Format.placeholder],
                                  visual: .ring(used ?? 0), level: .forDiskUsed(used))
        case .fan:
            return MenuBarContent(kind: kind, label: nil, lines: [Format.rpm(s.fans.map(\.rpm).max())],
                                  visual: .symbol(kind.systemImage))
        case .power:
            return MenuBarContent(kind: kind, label: nil, lines: [Format.watts(s.systemPower)],
                                  visual: .symbol(kind.systemImage))
        case .battery:
            let low = s.bluetooth.compactMap(\.lowest).min()
            return MenuBarContent(kind: kind, label: nil,
                                  lines: [low.map { "\($0)%" } ?? Format.placeholder],
                                  visual: .symbol(batterySymbol(low)),
                                  level: batteryLevel(low, threshold: batteryThreshold))
        }
    }
}
