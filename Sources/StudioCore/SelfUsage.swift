import Foundation

/// App tự đo mình: phần CPU app dùng giữa hai lần lấy mẫu và số lần vẽ lại thanh menu.
/// Ghi vào báo cáo phần cứng để biết app có chạy nặng bất thường không.
public enum SelfUsage {
    /// Trung bình quá mức này (phần của một lõi) khi chạy nền là bất thường.
    public static let heavyFraction = 0.15

    /// Phần của một lõi đã dùng giữa hai lần đo; nil nếu đồng hồ đứng hoặc số liệu lùi.
    public static func fraction(cpuBefore: TimeInterval, cpuNow: TimeInterval, wallBefore: TimeInterval, wallNow: TimeInterval) -> Double? {
        let wall = wallNow - wallBefore
        let cpu = cpuNow - cpuBefore
        guard wall > 0, cpu >= 0 else { return nil }
        return cpu / wall
    }

    public static func report(fractions: [Double], menuBarRedraws: Int, seconds: TimeInterval) -> [String] {
        guard let peak = fractions.max(), seconds > 0 else { return ["[Chính app] chưa có số liệu"] }
        let mean = fractions.reduce(0, +) / Double(fractions.count)
        func p(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }
        var line = "[Chính app] CPU trung bình \(p(mean)) một lõi, cao nhất \(p(peak)), trong \(fractions.count) lần đo; "
        line += String(format: "vẽ lại thanh menu %.1f lần mỗi giây", Double(menuBarRedraws) / seconds)
        return [line + (mean > heavyFraction ? " · CAO BẤT THƯỜNG" : "")]
    }
}

/// Bộ đếm dùng chung giữa các luồng (giao diện tăng, phần đo đọc).
public final class EventCounter: @unchecked Sendable {
    public static let menuBarRedraws = EventCounter()
    private let lock = NSLock()
    private var count = 0

    public init() {}

    public func add() { lock.lock(); count += 1; lock.unlock() }

    public var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}
