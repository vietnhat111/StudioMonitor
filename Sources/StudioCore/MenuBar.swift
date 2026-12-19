import Foundation

/// Các ô có thể đặt trên thanh menu.
public enum MenuBarItemKind: String, CaseIterable, Identifiable, Sendable {
    case cpu, gpu, memory, temperature, network, disk, fan, power

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "Bộ nhớ"
        case .temperature: return "Nhiệt độ"
        case .network: return "Mạng"
        case .disk: return "Ổ đĩa"
        case .fan: return "Quạt"
        case .power: return "Điện năng"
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
        case .fan: return "fan"
        case .power: return "bolt.fill"
        }
    }

    public static let defaultItems: [MenuBarItemKind] = [.cpu, .memory, .temperature, .network]

    /// Đọc danh sách từ chuỗi lưu trữ: bỏ giá trị lạ, bỏ trùng, giữ thứ tự chuẩn.
    public static func parse(_ raw: [String]) -> [MenuBarItemKind] {
        let set = Set(raw.compactMap(MenuBarItemKind.init(rawValue:)))
        return allCases.filter(set.contains)
    }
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

    public init(kind: MenuBarItemKind, label: String?, lines: [String], visual: MenuBarVisual,
                level: UsageLevel = .normal) {
        self.kind = kind; self.label = label; self.lines = lines; self.visual = visual; self.level = level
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
    public static func content(for kind: MenuBarItemKind, snapshot s: MetricsSnapshot?,
                               history: [HistoryPoint], showGraph: Bool) -> MenuBarContent {
        guard let s else {
            return MenuBarContent(kind: kind, label: shortLabel(kind), lines: [Format.placeholder], visual: .none)
        }
        func bars(_ f: (HistoryPoint) -> Double?) -> MenuBarVisual {
            showGraph ? .bars(Sparkline.tail(history.map { f($0) ?? 0 })) : .none
        }
        switch kind {
        case .cpu:
            return MenuBarContent(kind: kind, label: "CPU", lines: [Format.percent(s.cpuTotal)],
                                  visual: bars { $0.cpu }, level: .forFraction(s.cpuTotal))
        case .gpu:
            let v = s.gpu?.device
            return MenuBarContent(kind: kind, label: "GPU", lines: [v.map(Format.percent) ?? Format.placeholder],
                                  visual: bars { $0.gpu }, level: .forFraction(v ?? 0))
        case .memory:
            let f = s.memory.fraction
            return MenuBarContent(kind: kind, label: "RAM", lines: [Format.percent(f)],
                                  visual: showGraph ? .ring(f) : .none, level: .forFraction(f))
        case .temperature:
            let t = s.temperatures.primary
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
        case .fan:
            return MenuBarContent(kind: kind, label: nil, lines: [Format.rpm(s.fans.map(\.rpm).max())],
                                  visual: .symbol(kind.systemImage))
        case .power:
            return MenuBarContent(kind: kind, label: nil, lines: [Format.watts(s.systemPower)],
                                  visual: .symbol(kind.systemImage))
        }
    }

    static func shortLabel(_ kind: MenuBarItemKind) -> String? {
        switch kind {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "RAM"
        default: return nil
        }
    }
}
