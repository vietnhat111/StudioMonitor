import Foundation

/// Thông tin cố định của máy, đọc một lần lúc khởi động.
public struct SystemInfo: Equatable, Sendable {
    public let computerName: String
    public let chip: String
    public let model: String
    public let osVersion: String
    public let performanceCores: Int
    public let efficiencyCores: Int
    public let gpuCores: Int?
    public let memoryBytes: UInt64
    /// Tên cụm nhân cao (perflevel0) và thấp (perflevel1) như hệ thống báo.
    public let performanceClusterName: String
    public let efficiencyClusterName: String

    public init(computerName: String, chip: String, model: String, osVersion: String, performanceCores: Int,
                efficiencyCores: Int, gpuCores: Int?, memoryBytes: UInt64,
                performanceClusterName: String = "Performance", efficiencyClusterName: String = "Efficiency") {
        self.computerName = computerName; self.chip = chip; self.model = model; self.osVersion = osVersion
        self.performanceCores = performanceCores; self.efficiencyCores = efficiencyCores
        self.gpuCores = gpuCores; self.memoryBytes = memoryBytes
        self.performanceClusterName = performanceClusterName; self.efficiencyClusterName = efficiencyClusterName
    }

    public var performanceTitle: String { CoreClusterName.title(performanceClusterName) }
    public var efficiencyTitle: String { CoreClusterName.title(efficiencyClusterName) }

    public static let unknown = SystemInfo(computerName: "Mac", chip: "Apple Silicon", model: "Mac", osVersion: "",
                                           performanceCores: 0, efficiencyCores: 0, gpuCores: nil, memoryBytes: 0)

    /// "6 lõi siêu xử lý + 12 lõi hiệu năng" cho giao diện.
    public var coreText: String {
        guard performanceCores + efficiencyCores > 0 else { return "" }
        let high = "\(performanceCores) lõi \(performanceTitle.lowercased())"
        return efficiencyCores > 0 ? "\(high) + \(efficiencyCores) lõi \(efficiencyTitle.lowercased())" : "\(high)"
    }

    /// "6P + 12E" (M5: "6S + 12P") hoặc rỗng nếu không biết.
    public var coreSummary: String {
        guard performanceCores + efficiencyCores > 0 else { return "" }
        let hi = CoreClusterName.short(performanceClusterName)
        guard efficiencyCores > 0 else { return "\(performanceCores)\(hi)" }
        return "\(performanceCores)\(hi) + \(efficiencyCores)\(CoreClusterName.short(efficiencyClusterName))"
    }
}

/// Byte cộng dồn từ lúc mở app (bỏ qua lần bộ đếm bị reset).
public struct SessionTotals: Equatable, Sendable {
    public private(set) var inBytes: UInt64 = 0
    public private(set) var outBytes: UInt64 = 0
    private var lastIn: UInt64?
    private var lastOut: UInt64?

    public init() {}

    public mutating func add(inCounter: UInt64, outCounter: UInt64) {
        if let lastIn, inCounter >= lastIn { inBytes &+= inCounter - lastIn }
        if let lastOut, outCounter >= lastOut { outBytes &+= outCounter - lastOut }
        lastIn = inCounter
        lastOut = outCounter
    }

    public static func == (a: SessionTotals, b: SessionTotals) -> Bool {
        a.inBytes == b.inBytes && a.outBytes == b.outBytes
    }
}

public struct NetworkInterface: Equatable, Sendable {
    public let name: String
    public let ipv4: String?
    public init(name: String, ipv4: String?) { self.name = name; self.ipv4 = ipv4 }
}

public enum Uptime {
    /// 93_784 giây → "1 ngày 2 giờ"; dưới 1 giờ → "5 phút".
    public static func describe(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return Format.placeholder }
        let total = Int(seconds)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days) ngày \(hours) giờ" }
        if hours > 0 { return "\(hours) giờ \(minutes) phút" }
        return "\(minutes) phút"
    }
}

public enum HistoryStats {
    public static func peak(_ history: [HistoryPoint], _ value: (HistoryPoint) -> Double?) -> Double {
        history.compactMap(value).filter(\.isFinite).max() ?? 0
    }
}
