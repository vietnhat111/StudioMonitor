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

    /// Câu báo cho người dùng khi app tự thấy mình dùng CPU cao.
    public static func warning(_ fraction: Double) -> String {
        "Studio Monitor vừa dùng trung bình \(Format.percentRounded(fraction)) một lõi CPU, cao bất thường. "
            + "App đã ghi lại nguyên nhân. Hãy lưu báo cáo phần cứng và gửi cho tác giả."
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

/// Cộng dồn thời gian từng việc trong vòng lấy mẫu, để biết việc nào tốn nhất trên máy thật.
public struct TickProfile: Sendable {
    private var totals: [String: TimeInterval] = [:]
    private var order: [String] = []
    public private(set) var ticks = 0

    public init() {}

    public mutating func add(_ name: String, _ seconds: TimeInterval) {
        guard seconds >= 0, seconds.isFinite else { return }
        if totals[name] == nil { order.append(name) }
        totals[name, default: 0] += seconds
    }

    public mutating func endTick() { ticks += 1 }

    /// Mili giây trung bình mỗi lần đo, việc tốn nhất trước.
    public func report() -> [String] {
        guard ticks > 0 else { return ["[Chi phí mỗi lần đo] chưa có số liệu"] }
        let rows = order.map { ($0, totals[$0, default: 0] / Double(ticks) * 1_000) }.sorted { $0.1 > $1.1 }
        let sum = rows.reduce(0) { $0 + $1.1 }
        return [String(format: "[Chi phí mỗi lần đo] tổng %.1f ms, trung bình trên %d lần: ", sum, ticks)
            + rows.map { String(format: "%@ %.2f", $0.0, $0.1) }.joined(separator: ", ")]
    }
}

/// Quy tắc tự chụp khi app dùng CPU cao: một nguồn cho mọi ngưỡng.
public enum SelfWatch {
    /// Trung bình từ mức này (phần của một lõi) trên `window` lần đo liên tiếp thì chụp.
    public static let captureFraction = 0.30
    public static let window = 10
    /// Không chụp dày hơn mức này.
    public static let cooldown: TimeInterval = 30 * 60
    public static let sampleSeconds = 3
    public static let fileName = "cpu-cao.txt"

    public static func shouldCapture(recent: [Double], now: TimeInterval, lastCapture: TimeInterval?,
                                     threshold: Double = captureFraction) -> Bool {
        guard recent.count >= window else { return false }
        if let lastCapture, now - lastCapture < cooldown { return false }
        let tail = recent.suffix(window)
        return tail.reduce(0, +) / Double(tail.count) >= threshold
    }

    /// Rút gọn kết quả lệnh `sample`: hàm nào chạy nhiều nhất, và nhánh gọi nặng nhất của từng luồng.
    /// Chỉ giữ tên hàm và tên thư viện, bỏ phần đường dẫn tệp.
    public static func digest(_ text: String, maxLines: Int = 70) -> [String] {
        let lines = text.components(separatedBy: "\n")
        var out: [String] = []
        if let start = lines.firstIndex(where: { $0.hasPrefix("Sort by top of stack") }) {
            out += lines[start...].prefix { !$0.hasPrefix("Binary Images") }.prefix(22).map { String($0.prefix(150)) }
        }
        if let start = lines.firstIndex(where: { $0.hasPrefix("Call graph:") }) {
            let graph = lines[(start + 1)...].prefix { !$0.hasPrefix("Total number in stack") }
            // Dòng có số mẫu lớn (từ 3 chữ số) là nhánh đang chạy nhiều.
            let heavy = graph.filter { line in
                guard let number = line.split(whereSeparator: { " +!:|".contains($0) }).first else { return false }
                return number.count >= 3 && number.allSatisfy(\.isNumber)
            }
            out += ["--- nhánh gọi nặng nhất"] + heavy.prefix(max(0, maxLines - out.count)).map {
                String($0.trimmingCharacters(in: .whitespaces).prefix(170))
            }
        }
        return out.filter { !$0.contains("/Users/") }
    }
}
