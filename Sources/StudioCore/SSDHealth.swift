import Foundation

/// Sức khoẻ SSD đọc từ nhật ký SMART/Health của NVMe (512 byte, theo chuẩn NVMe).
public struct SSDHealth: Equatable, Sendable {
    public let name: String
    /// % tuổi thọ đã dùng theo ước tính của nhà sản xuất (có thể vượt 100).
    public let percentageUsed: Int
    public let availableSpare: Int
    public let spareThreshold: Int
    public let criticalWarning: UInt8
    public let temperature: Double?
    public let bytesRead: Double
    public let bytesWritten: Double
    public let powerCycles: UInt64
    public let powerOnHours: UInt64
    public let unsafeShutdowns: UInt64
    public let mediaErrors: UInt64

    public static let logSize = 512
    /// Chuẩn NVMe: 1 đơn vị dữ liệu = 1000 × 512 byte.
    static let dataUnit = 512_000.0
    static let kelvinOffset = 273.0

    /// nil nếu dữ liệu thiếu hoặc toàn số 0 (ổ không trả lời).
    public init?(name: String, log: [UInt8]) {
        guard log.count >= Self.logSize, log.contains(where: { $0 != 0 }) else { return nil }
        /// Số 128 bit little-endian; 64 bit thấp là quá đủ cho mọi ổ thực tế.
        func number(_ offset: Int) -> UInt64 {
            (0..<8).reduce(0) { $0 | UInt64(log[offset + $1]) << (8 * UInt64($1)) }
        }
        self.name = name
        criticalWarning = log[0]
        let kelvin = Double(UInt16(log[1]) | UInt16(log[2]) << 8)
        temperature = kelvin > Self.kelvinOffset ? kelvin - Self.kelvinOffset : nil
        availableSpare = Int(log[3])
        spareThreshold = Int(log[4])
        percentageUsed = Int(log[5])
        bytesRead = Double(number(32)) * Self.dataUnit
        bytesWritten = Double(number(48)) * Self.dataUnit
        powerCycles = number(112)
        powerOnHours = number(128)
        unsafeShutdowns = number(144)
        mediaErrors = number(160)
    }

    public var lifeLeftPercent: Int { max(0, 100 - percentageUsed) }

    public var needsAttention: Bool {
        criticalWarning != 0 || percentageUsed >= 90 || mediaErrors > 0
            || (spareThreshold > 0 && availableSpare < spareThreshold)
    }
}

/// Dự báo tuổi thọ SSD theo lượng ghi thực tế trong lịch sử của app.
public enum SSDLifespan {
    public enum Forecast: Equatable, Sendable {
        /// Ổ mới hao quá ít (số % làm tròn) nên chưa suy ra được tổng lượng ghi chịu được.
        case tooEarly
        /// Chưa đủ lịch sử để biết mỗi ngày ghi bao nhiêu.
        case needsHistory
        case years(Double)
    }

    /// % đã dùng là số nguyên: ở 1% sai số có thể gấp đôi, từ 3% mới đáng tin.
    public static let minimumUsedPercent = 3
    public static let minimumMinutes = 24 * 60
    public static let maximumYears = 50.0

    /// Byte ghi trung bình mỗi ngày, tính trên thời gian app có theo dõi.
    public static func dailyWrites(_ buckets: [HistoryBucket]) -> Double? {
        guard buckets.count >= minimumMinutes else { return nil }
        return buckets.map(\.diskWrite).reduce(0, +) / Double(buckets.count) * 86_400
    }

    public static func forecast(_ h: SSDHealth, dailyWrites: Double?) -> Forecast {
        guard h.percentageUsed >= minimumUsedPercent, h.bytesWritten > 0 else { return .tooEarly }
        guard let dailyWrites, dailyWrites > 0 else { return .needsHistory }
        let endurance = h.bytesWritten / (Double(h.percentageUsed) / 100)
        let left = max(0, endurance - h.bytesWritten)
        return .years(min(maximumYears, left / dailyWrites / 365))
    }

    public static func describe(_ f: Forecast) -> String {
        switch f {
        case .tooEarly: return "Ổ còn mới, mức hao mòn chưa đủ để ước tính"
        case .needsHistory: return "Cần đủ 1 ngày số liệu để ước tính"
        case .years(let y) where y >= maximumYears: return "Trên \(Int(maximumYears)) năm"
        case .years(let y) where y < 1: return "Dưới 1 năm"
        case .years(let y): return "Khoảng \(Int(y.rounded())) năm"
        }
    }
}
