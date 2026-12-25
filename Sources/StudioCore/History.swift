import Foundation

/// Một điểm lịch sử gộp (trung bình) trong một khoảng thời gian. Lưu xuống ổ đĩa theo phút.
/// Khoá JSON ngắn để file nhỏ; thiếu khoá → 0/nil để đọc được dữ liệu cũ hoặc hỏng một phần.
public struct HistoryBucket: Codable, Equatable, Sendable {
    public var time: TimeInterval          // giây kể từ 1970, đầu khoảng
    public var cpu: Double
    public var cpuSystem: Double
    public var memory: Double
    public var networkIn: Double
    public var networkOut: Double
    public var diskRead: Double
    public var diskWrite: Double
    public var gpu: Double?
    public var temperature: Double?
    public var power: Double?
    /// Phần thời gian bị giảm tốc vì nhiệt (0…1); nil = không theo dõi. Từ 1.5.0 b22.
    public var throttled: Double?
    /// Tốc độ quạt nhanh nhất (rpm). Từ 1.5.0 b22.
    public var fan: Double?
    /// Nhiệt độ cao nhất trong khoảng, khi khác mức trung bình. Từ 1.6.0 b42.
    public var maxTemperature: Double?
    /// Từ 1.6.0 b48: áp lực bộ nhớ (0…1), swap (byte), độ trễ (ms), phần thời gian mất mạng (0…1).
    public var memoryPressure: Double?
    public var swap: Double?
    public var latency: Double?
    public var offline: Double?
    public var peakTemperature: Double? { maxTemperature ?? temperature }

    public init(time: TimeInterval, cpu: Double, cpuSystem: Double, memory: Double, networkIn: Double,
                networkOut: Double, diskRead: Double, diskWrite: Double, gpu: Double?, temperature: Double?,
                power: Double?, throttled: Double? = nil, fan: Double? = nil,
                maxTemperature: Double? = nil, memoryPressure: Double? = nil, swap: Double? = nil,
                latency: Double? = nil, offline: Double? = nil) {
        self.time = time; self.cpu = cpu; self.cpuSystem = cpuSystem; self.memory = memory
        self.networkIn = networkIn; self.networkOut = networkOut; self.diskRead = diskRead
        self.diskWrite = diskWrite; self.gpu = gpu; self.temperature = temperature; self.power = power
        self.throttled = throttled; self.fan = fan; self.maxTemperature = maxTemperature
        self.memoryPressure = memoryPressure; self.swap = swap; self.latency = latency; self.offline = offline
    }

    public init(_ p: HistoryPoint) {
        self.init(time: p.timestamp.timeIntervalSince1970, cpu: p.cpu, cpuSystem: p.cpuSystem, memory: p.memory,
                  networkIn: p.networkIn, networkOut: p.networkOut, diskRead: p.diskRead, diskWrite: p.diskWrite,
                  gpu: p.gpu, temperature: p.temperature, power: p.power, throttled: p.throttled, fan: p.fan,
                  memoryPressure: p.memoryPressure, swap: p.swap, latency: p.latency, offline: p.offline)
    }

    enum CodingKeys: String, CodingKey {
        case time = "t", cpu = "c", cpuSystem = "cs", memory = "m", networkIn = "ni", networkOut = "no"
        case diskRead = "dr", diskWrite = "dw", gpu = "g", temperature = "tp", power = "p"
        case throttled = "th", fan = "f", maxTemperature = "tx"
        case memoryPressure = "mp", swap = "sw", latency = "la", offline = "of"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func num(_ k: CodingKeys) -> Double { ((try? c.decodeIfPresent(Double.self, forKey: k)) ?? nil) ?? 0 }
        func opt(_ k: CodingKeys) -> Double? { (try? c.decodeIfPresent(Double.self, forKey: k)) ?? nil }
        guard let t = opt(.time), t.isFinite else {
            throw DecodingError.dataCorruptedError(forKey: .time, in: c, debugDescription: "thiếu thời gian")
        }
        self.init(time: t, cpu: num(.cpu), cpuSystem: num(.cpuSystem), memory: num(.memory),
                  networkIn: num(.networkIn), networkOut: num(.networkOut), diskRead: num(.diskRead),
                  diskWrite: num(.diskWrite), gpu: opt(.gpu), temperature: opt(.temperature), power: opt(.power),
                  throttled: opt(.throttled), fan: opt(.fan), maxTemperature: opt(.maxTemperature),
                  memoryPressure: opt(.memoryPressure), swap: opt(.swap), latency: opt(.latency), offline: opt(.offline))
    }

    /// Trung bình các bucket; trường tuỳ chọn chỉ tính trên giá trị có mặt.
    public static func average(_ items: [HistoryBucket], time: TimeInterval) -> HistoryBucket? {
        guard !items.isEmpty else { return nil }
        let n = Double(items.count)
        func avg(_ f: (HistoryBucket) -> Double) -> Double { items.map(f).reduce(0, +) / n }
        func avgOpt(_ f: (HistoryBucket) -> Double?) -> Double? {
            let v = items.compactMap(f)
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        let mean = avgOpt(\.temperature), top = items.compactMap(\.peakTemperature).max()
        return HistoryBucket(time: time, cpu: avg(\.cpu), cpuSystem: avg(\.cpuSystem), memory: avg(\.memory),
                             networkIn: avg(\.networkIn), networkOut: avg(\.networkOut),
                             diskRead: avg(\.diskRead), diskWrite: avg(\.diskWrite),
                             gpu: avgOpt(\.gpu), temperature: mean, power: avgOpt(\.power),
                             throttled: avgOpt(\.throttled), fan: avgOpt(\.fan), maxTemperature: top == mean ? nil : top,
                             memoryPressure: avgOpt(\.memoryPressure), swap: avgOpt(\.swap),
                             latency: avgOpt(\.latency), offline: avgOpt(\.offline))
    }
}

/// Gom các mẫu liên tiếp thành bucket theo độ rộng cố định (mặc định 1 phút).
public struct BucketAggregator: Sendable {
    public let width: TimeInterval
    private var slotStart: TimeInterval?
    private var pending: [HistoryBucket] = []

    public init(width: TimeInterval = HistoryRetention.bucketWidth) {
        precondition(width > 0)
        self.width = width
    }

    public func slot(of time: TimeInterval) -> TimeInterval { (time / width).rounded(.down) * width }

    /// Thêm mẫu; trả về bucket đã đủ khi mẫu mới thuộc khoảng kế tiếp.
    public mutating func add(_ sample: HistoryBucket) -> HistoryBucket? {
        let s = slot(of: sample.time)
        var finished: HistoryBucket?
        if let start = slotStart, s != start {
            finished = HistoryBucket.average(pending, time: start)
            pending.removeAll()
        }
        slotStart = s
        pending.append(sample)
        return finished
    }

    /// Bucket của khoảng đang gom dở (để hiển thị ngay).
    public var partial: HistoryBucket? {
        guard let start = slotStart else { return nil }
        return HistoryBucket.average(pending, time: start)
    }
}

public enum HistoryRetention {
    public static let bucketWidth: TimeInterval = 60
    public static let keep: TimeInterval = 7 * 86_400
}

/// Khoảng thời gian xem biểu đồ.
public enum HistoryRange: String, CaseIterable, Identifiable, Sendable {
    case tenMinutes = "10m", hour = "1h", day = "1d", week = "1w"

    public var id: String { rawValue }

    public var span: TimeInterval {
        switch self {
        case .tenMinutes: return 600
        case .hour: return 3_600
        case .day: return 86_400
        case .week: return 604_800
        }
    }

    /// Số điểm vẽ trên biểu đồ.
    public var slotCount: Int {
        switch self {
        case .tenMinutes: return MonitorDefaults.historyCapacity
        case .hour: return 60
        case .day: return 288
        case .week: return 336
        }
    }

    public var title: String {
        switch self {
        case .tenMinutes: return "10 phút"
        case .hour: return "1 giờ"
        case .day: return "1 ngày"
        case .week: return "1 tuần"
        }
    }

    public var agoCaption: String { "\(title) trước" }

    /// Khoảng 10 phút dùng mẫu trực tiếp trong bộ nhớ; các khoảng khác dùng bucket đã lưu.
    public var usesLiveSamples: Bool { self == .tenMinutes }

    /// Số giây mỗi điểm trên biểu đồ (để tính điện năng): mẫu trực tiếp theo chu kỳ lấy mẫu, còn lại theo ô.
    public func slotSeconds(sampleInterval: TimeInterval) -> TimeInterval {
        usesLiveSamples ? sampleInterval : span / Double(slotCount)
    }
}

public enum HistoryDownsampler {
    /// Chia [now − span, now) thành `slotCount` ô, mỗi ô là trung bình các bucket rơi vào; ô trống → nil
    /// (máy ngủ / app tắt) để biểu đồ ngắt đoạn thay vì nối thẳng. `buckets` phải tăng dần theo thời gian.
    public static func slots(_ buckets: [HistoryBucket], range: HistoryRange, now: TimeInterval) -> [HistoryBucket?] {
        let count = range.slotCount
        let width = range.span / Double(count)
        let start = now - range.span
        var result = [HistoryBucket?](repeating: nil, count: count)
        var group: [HistoryBucket] = []
        var groupIndex = -1
        func flush() {
            if groupIndex >= 0, groupIndex < count {
                result[groupIndex] = HistoryBucket.average(group, time: start + Double(groupIndex) * width)
            }
            group.removeAll(keepingCapacity: true)
        }
        for b in buckets where b.time >= start && b.time < now {
            let i = min(count - 1, Int((b.time - start) / width))
            if i != groupIndex { flush(); groupIndex = i }
            group.append(b)
        }
        flush()
        return result
    }

    /// Thời điểm giữa của từng ô (để hiện khi rê chuột lên biểu đồ).
    public static func slotTimes(range: HistoryRange, now: TimeInterval) -> [Date] {
        let count = range.slotCount
        let width = range.span / Double(count)
        let start = now - range.span
        return (0..<count).map { Date(timeIntervalSince1970: start + (Double($0) + 0.5) * width) }
    }

    /// Bỏ bucket quá cũ.
    public static func pruned(_ buckets: [HistoryBucket], now: TimeInterval,
                              keep: TimeInterval = HistoryRetention.keep) -> [HistoryBucket] {
        RecordLines.pruned(buckets, now: now, keep: keep)
    }

    /// Đỉnh của một trường trên dãy ô (bỏ ô trống).
    public static func peak(_ slots: [HistoryBucket?], _ value: (HistoryBucket) -> Double?) -> Double? {
        slots.compactMap { $0.flatMap(value) }.filter(\.isFinite).max()
    }

    public static func average(_ slots: [HistoryBucket?], _ value: (HistoryBucket) -> Double?) -> Double? {
        let v = slots.compactMap { $0.flatMap(value) }.filter(\.isFinite)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
}
