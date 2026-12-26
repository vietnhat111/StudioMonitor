/// Bộ đếm tick của một nhân CPU (đơn vị tick hệ thống, chỉ tăng).
public struct CPUTicks: Equatable, Sendable {
    public var user: UInt64
    public var system: UInt64
    public var idle: UInt64
    public var nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user; self.system = system; self.idle = idle; self.nice = nice
    }

    public static let zero = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)

    public var busy: UInt64 { user &+ system &+ nice }
    public var total: UInt64 { busy &+ idle }

    public static func + (a: CPUTicks, b: CPUTicks) -> CPUTicks {
        CPUTicks(user: a.user &+ b.user, system: a.system &+ b.system,
                 idle: a.idle &+ b.idle, nice: a.nice &+ b.nice)
    }
}

public enum CPUUsage {
    /// Tỉ lệ bận (0…1) giữa hai lần đọc. Bộ đếm bị reset / lùi → 0.
    public static func fraction(previous: CPUTicks, current: CPUTicks) -> Double {
        guard current.total > previous.total, current.busy >= previous.busy else { return 0 }
        let total = Double(current.total - previous.total)
        let busy = Double(current.busy - previous.busy)
        return min(1, max(0, busy / total))
    }

    /// Tách tải thành người dùng (gồm nice) và hệ thống, 0…1.
    public static func load(previous: CPUTicks, current: CPUTicks) -> CPULoad {
        guard current.total > previous.total, current.busy >= previous.busy,
              current.user &+ current.nice >= previous.user &+ previous.nice,
              current.system >= previous.system else { return .zero }
        let total = Double(current.total - previous.total)
        let user = Double((current.user &+ current.nice) - (previous.user &+ previous.nice)) / total
        let system = Double(current.system - previous.system) / total
        return CPULoad(user: min(1, max(0, user)), system: min(1, max(0, system)))
    }

    /// Tính cho cả danh sách nhân. Số nhân thay đổi → coi như lần đầu (trả 0).
    public static func fractions(previous: [CPUTicks], current: [CPUTicks]) -> [Double] {
        guard previous.count == current.count else { return current.map { _ in 0 } }
        return zip(previous, current).map { fraction(previous: $0, current: $1) }
    }
}

public struct CPULoad: Equatable, Sendable {
    public let user: Double
    public let system: Double
    public init(user: Double, system: Double) { self.user = user; self.system = system }
    public static let zero = CPULoad(user: 0, system: 0)
    public var total: Double { min(1, user + system) }
}

/// Tên cụm nhân do hệ thống báo (sysctl hw.perflevelN.name): "Performance", "Efficiency",
/// từ M5 có "Super". Đổi sang chữ hiển thị — một chỗ.
public enum CoreClusterName {
    /// "Hiệu năng" → "Lõi hiệu năng"; cụm không rõ tên → "Lõi".
    public static func coreTitle(_ title: String) -> String {
        title == Self.title("") ? title : "Lõi " + title.lowercased()
    }

    public static func title(_ raw: String) -> String {
        switch raw.lowercased() {
        case "super": return "Siêu xử lý"
        case "performance": return "Hiệu năng"
        case "efficiency": return "Tiết kiệm điện"
        case "": return "Lõi"
        default: return raw
        }
    }

    /// Chữ viết tắt cho "6S + 12P".
    public static func short(_ raw: String) -> String {
        guard let first = raw.first else { return "?" }
        return String(first).uppercased()
    }
}

public enum CoreKind: String, Sendable {
    case performance = "P"
    case efficiency = "E"
    case unknown = "?"
}

public struct CoreUsage: Identifiable, Equatable, Sendable {
    public let id: Int
    public let kind: CoreKind
    public let fraction: Double
    public init(id: Int, kind: CoreKind, fraction: Double) {
        self.id = id; self.kind = kind; self.fraction = fraction
    }
}

public enum CoreLayout {
    /// Trên Apple Silicon, các nhân E được đánh số trước, sau đó tới nhân P.
    /// Nếu số liệu không khớp tổng số nhân thì trả `.unknown` cho tất cả.
    public static func kinds(total: Int, efficiency: Int, performance: Int) -> [CoreKind] {
        guard total > 0 else { return [] }
        guard efficiency >= 0, performance >= 0, efficiency + performance == total else {
            return Array(repeating: .unknown, count: total)
        }
        return Array(repeating: .efficiency, count: efficiency)
            + Array(repeating: .performance, count: performance)
    }
}
