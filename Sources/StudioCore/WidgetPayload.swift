import Foundation

/// Dữ liệu app ghi ra file để widget đọc (widget chạy trong sandbox, không tự đo được hết).
/// Đọc chịu lỗi: thiếu khoá → mặc định, để app và widget khác phiên bản vẫn hiểu nhau.
public struct WidgetPayload: Codable, Equatable, Sendable {
    public static let fileName = "widget.json"
    public static let folderName = "StudioMonitor"
    /// Sau chừng này thời gian không được app cập nhật thì widget báo "app chưa chạy".
    public static let staleAfter: TimeInterval = 15 * 60
    public static let historySlots = 60
    public static let maxBatteries = 6

    public struct Battery: Codable, Equatable, Sendable, Identifiable {
        public var id: String { name }
        public let name: String
        public let kind: String
        public let percent: Int
        public init(name: String, kind: String, percent: Int) { self.name = name; self.kind = kind; self.percent = percent }
        public var deviceKind: BluetoothDeviceKind { BluetoothDeviceKind(rawValue: kind) ?? .other }
    }

    public var updated: Date
    public var computerName: String
    public var chip: String
    public var cpu: Double
    public var memory: Double
    public var memoryUsed: UInt64
    public var memoryTotal: UInt64
    public var gpu: Double?
    public var temperature: Double?
    public var power: Double?
    public var networkIn: Double
    public var networkOut: Double
    /// 60 điểm của giờ gần nhất (mỗi phút), nil = không có số liệu.
    public var cpuHistory: [Double?]
    public var memoryHistory: [Double?]
    public var temperatureHistory: [Double?]
    /// Từ 1.5.
    public var gpuHistory: [Double?] = []
    public var powerHistory: [Double?] = []
    public var networkHistory: [Double?] = []
    public var batteries: [Battery]

    public init(updated: Date, computerName: String, chip: String, cpu: Double, memory: Double,
                memoryUsed: UInt64, memoryTotal: UInt64, gpu: Double?, temperature: Double?, power: Double?,
                networkIn: Double, networkOut: Double, cpuHistory: [Double?], memoryHistory: [Double?],
                temperatureHistory: [Double?], batteries: [Battery],
                gpuHistory: [Double?] = [], powerHistory: [Double?] = [], networkHistory: [Double?] = []) {
        self.updated = updated; self.computerName = computerName; self.chip = chip
        self.cpu = cpu; self.memory = memory; self.memoryUsed = memoryUsed; self.memoryTotal = memoryTotal
        self.gpu = gpu; self.temperature = temperature; self.power = power
        self.networkIn = networkIn; self.networkOut = networkOut
        self.cpuHistory = cpuHistory; self.memoryHistory = memoryHistory
        self.temperatureHistory = temperatureHistory; self.batteries = batteries
        self.gpuHistory = gpuHistory; self.powerHistory = powerHistory; self.networkHistory = networkHistory
    }

    /// Dựng từ số liệu hiện tại + lịch sử theo phút (giờ gần nhất).
    public static func make(snapshot s: MetricsSnapshot, lastHour: [HistoryBucket?], info: SystemInfo) -> WidgetPayload {
        let slots = Array(lastHour.suffix(historySlots))
        let batteries = s.bluetooth.compactMap { d in
            d.lowest.map { Battery(name: d.name, kind: d.kind.rawValue, percent: $0) }
        }
        return WidgetPayload(
            updated: s.timestamp, computerName: info.computerName, chip: info.chip,
            cpu: s.cpuTotal, memory: s.memory.fraction, memoryUsed: s.memory.used, memoryTotal: s.memory.total,
            gpu: s.gpu?.device, temperature: s.temperatures.primary, power: s.systemPower,
            networkIn: s.network.inPerSecond, networkOut: s.network.outPerSecond,
            cpuHistory: slots.map { $0?.cpu }, memoryHistory: slots.map { $0?.memory },
            temperatureHistory: slots.map { $0?.temperature },
            batteries: Array(batteries.sorted { $0.percent < $1.percent }.prefix(maxBatteries)),
            gpuHistory: slots.map { $0?.gpu }, powerHistory: slots.map { $0?.power },
            networkHistory: slots.map { $0?.networkIn })
    }

    public func isStale(now: Date) -> Bool { now.timeIntervalSince(updated) > Self.staleAfter }

    public var lowestBattery: Battery? { batteries.min { $0.percent < $1.percent } }

    // MARK: Codable chịu lỗi

    enum CodingKeys: String, CodingKey {
        case updated, computerName, chip, cpu, memory, memoryUsed, memoryTotal, gpu, temperature, power
        case networkIn, networkOut, cpuHistory, memoryHistory, temperatureHistory, batteries
        case gpuHistory, powerHistory, networkHistory
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ t: T.Type, _ k: CodingKeys) -> T? { (try? c.decodeIfPresent(t, forKey: k)) ?? nil }
        guard let updated = v(Date.self, .updated) else {
            throw DecodingError.dataCorruptedError(forKey: .updated, in: c, debugDescription: "thiếu thời gian")
        }
        self.init(updated: updated, computerName: v(String.self, .computerName) ?? "Mac",
                  chip: v(String.self, .chip) ?? "", cpu: v(Double.self, .cpu) ?? 0,
                  memory: v(Double.self, .memory) ?? 0, memoryUsed: v(UInt64.self, .memoryUsed) ?? 0,
                  memoryTotal: v(UInt64.self, .memoryTotal) ?? 0, gpu: v(Double.self, .gpu),
                  temperature: v(Double.self, .temperature), power: v(Double.self, .power),
                  networkIn: v(Double.self, .networkIn) ?? 0, networkOut: v(Double.self, .networkOut) ?? 0,
                  cpuHistory: v([Double?].self, .cpuHistory) ?? [],
                  memoryHistory: v([Double?].self, .memoryHistory) ?? [],
                  temperatureHistory: v([Double?].self, .temperatureHistory) ?? [],
                  batteries: v([Battery].self, .batteries) ?? [],
                  gpuHistory: v([Double?].self, .gpuHistory) ?? [],
                  powerHistory: v([Double?].self, .powerHistory) ?? [],
                  networkHistory: v([Double?].self, .networkHistory) ?? [])
    }

    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    public static func decode(_ data: Data?) -> WidgetPayload? {
        guard let data else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return try? d.decode(WidgetPayload.self, from: data)
    }

    public func encoded() -> Data? { try? Self.encoder.encode(self) }
}
