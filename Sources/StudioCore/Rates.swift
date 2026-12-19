import Foundation

public enum Rate {
    /// Byte/giây giữa hai giá trị bộ đếm. Bộ đếm lùi (reset, tràn) hoặc thời gian ≤ 0 → 0.
    public static func perSecond(previous: UInt64, current: UInt64, elapsed: TimeInterval) -> Double {
        guard elapsed > 0, current >= previous else { return 0 }
        return Double(current - previous) / elapsed
    }
}

/// Theo dõi tốc độ của một cặp bộ đếm (vào/ra, đọc/ghi). Dùng chung cho mạng và ổ đĩa.
public struct CounterPairRate: Sendable {
    private var last: (a: UInt64, b: UInt64, time: TimeInterval)?

    public init() {}

    /// Lần gọi đầu tiên trả (0, 0) vì chưa có mốc so sánh.
    public mutating func update(a: UInt64, b: UInt64, time: TimeInterval) -> (a: Double, b: Double) {
        defer { last = (a, b, time) }
        guard let last else { return (0, 0) }
        let dt = time - last.time
        return (Rate.perSecond(previous: last.a, current: a, elapsed: dt),
                Rate.perSecond(previous: last.b, current: b, elapsed: dt))
    }
}
