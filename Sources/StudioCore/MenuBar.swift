import Foundation

/// Các ô có thể đặt trên thanh menu.
public enum MenuBarItemKind: String, CaseIterable, Identifiable, Sendable {
    case cpu, gpu, memory, temperature, network, disk, fan, power

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "RAM"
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
        case .gpu: return "rectangle.3.group"
        case .memory: return "memorychip"
        case .temperature: return "thermometer.medium"
        case .network: return "network"
        case .disk: return "internaldrive"
        case .fan: return "fan"
        case .power: return "bolt"
        }
    }

    public static let defaultItems: [MenuBarItemKind] = [.cpu, .memory, .temperature, .network]

    /// Đọc danh sách từ chuỗi lưu trữ: bỏ giá trị lạ, bỏ trùng, giữ thứ tự chuẩn.
    public static func parse(_ raw: [String]) -> [MenuBarItemKind] {
        let set = Set(raw.compactMap(MenuBarItemKind.init(rawValue:)))
        return allCases.filter(set.contains)
    }
}

/// Nội dung vẽ cho một ô: nhãn nhỏ, 1–2 dòng chữ, biểu đồ tuỳ chọn.
public struct MenuBarContent: Equatable, Sendable {
    public let label: String?
    public let lines: [String]
    public let graph: [Double]?

    public init(label: String?, lines: [String], graph: [Double]?) {
        self.label = label; self.lines = lines; self.graph = graph
    }
}

public enum Sparkline {
    public static let barCount = 14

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
        guard let s else { return MenuBarContent(label: kind.title, lines: [Format.placeholder], graph: nil) }
        func graph(_ f: (HistoryPoint) -> Double?) -> [Double]? {
            showGraph ? Sparkline.tail(history.map { f($0) ?? 0 }) : nil
        }
        switch kind {
        case .cpu:
            return MenuBarContent(label: "CPU", lines: [Format.percent(s.cpuTotal)], graph: graph { $0.cpu })
        case .gpu:
            return MenuBarContent(label: "GPU", lines: [s.gpu.map { Format.percent($0.device) } ?? Format.placeholder],
                                  graph: graph { $0.gpu })
        case .memory:
            return MenuBarContent(label: "RAM", lines: [Format.percent(s.memory.fraction)], graph: graph { $0.memory })
        case .temperature:
            return MenuBarContent(label: nil, lines: [Format.celsius(s.temperatures.primary)], graph: nil)
        case .network:
            return MenuBarContent(label: nil, lines: ["↑ " + Format.compactRate(s.network.outPerSecond),
                                                      "↓ " + Format.compactRate(s.network.inPerSecond)], graph: nil)
        case .disk:
            return MenuBarContent(label: nil, lines: ["R " + Format.compactRate(s.disk.inPerSecond),
                                                      "W " + Format.compactRate(s.disk.outPerSecond)], graph: nil)
        case .fan:
            return MenuBarContent(label: nil, lines: [Format.rpm(s.fans.map(\.rpm).max())], graph: nil)
        case .power:
            return MenuBarContent(label: nil, lines: [Format.watts(s.systemPower)], graph: nil)
        }
    }
}
