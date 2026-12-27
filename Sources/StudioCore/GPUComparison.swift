import Foundation

/// So hai cách đo tải GPU trên cùng một chuỗi thời điểm: thời gian GPU thật sự chạy (app dùng)
/// và "Device Utilization" do driver báo (Stats dùng). Dùng trong báo cáo phần cứng.
public struct GPUComparison: Equatable, Sendable {
    public struct Pair: Equatable, Sendable {
        public let measured: Double
        public let driver: Double
        public init(measured: Double, driver: Double) { self.measured = measured; self.driver = driver }
    }

    /// Dưới mức này coi như GPU nghỉ.
    public static let idleFraction = 0.02

    public let count: Int
    public let measuredMean: Double
    public let driverMean: Double
    /// Chênh lệch tuyệt đối trung bình giữa hai số cùng thời điểm.
    public let meanGap: Double
    /// Số lần driver báo 0 trong khi GPU vẫn chạy.
    public let driverDropouts: Int

    public static func make(_ pairs: [Pair]) -> GPUComparison? {
        guard !pairs.isEmpty else { return nil }
        let n = Double(pairs.count)
        return GPUComparison(count: pairs.count,
                             measuredMean: pairs.reduce(0) { $0 + $1.measured } / n,
                             driverMean: pairs.reduce(0) { $0 + $1.driver } / n,
                             meanGap: pairs.reduce(0) { $0 + abs($1.measured - $1.driver) } / n,
                             driverDropouts: pairs.filter { $0.driver == 0 && $0.measured > idleFraction }.count)
    }

    public static func report(_ pairs: [Pair]) -> [String] {
        guard let c = make(pairs) else { return ["[So GPU] chưa có số liệu, cần bật mục Số liệu chip"] }
        func p(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }
        return ["[So GPU] \(c.count) lần đo: app trung bình \(p(c.measuredMean)), driver trung bình \(p(c.driverMean)), lệch trung bình mỗi lần \(p(c.meanGap)), driver báo 0 khi GPU đang chạy \(c.driverDropouts) lần",
                "  app/driver: " + pairs.map { String(format: "%.0f/%.0f", $0.measured * 100, $0.driver * 100) }.joined(separator: " ")]
    }
}
