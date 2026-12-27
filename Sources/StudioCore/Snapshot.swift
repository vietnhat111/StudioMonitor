import Foundation

public struct GPUUsage: Equatable, Sendable {
    public let device: Double      // 0…1
    public let renderer: Double?   // 0…1
    public let memoryBytes: UInt64?
    /// Số của driver (nguồn mà Stats hiển thị), chỉ giữ khi `device` đã được thay bằng mức đo riêng.
    public let driver: Double?
    public init(device: Double, renderer: Double?, memoryBytes: UInt64?, driver: Double? = nil) {
        self.device = device; self.renderer = renderer; self.memoryBytes = memoryBytes; self.driver = driver
    }

    /// Thay số tức thời của driver (hay tụt về 0 khi hai app cùng đọc) bằng mức trung bình đo được.
    public func measured(_ active: Double?) -> GPUUsage {
        guard let active else { return self }
        return GPUUsage(device: active, renderer: renderer, memoryBytes: memoryBytes, driver: device)
    }
}

public struct IORates: Equatable, Sendable {
    public let inPerSecond: Double
    public let outPerSecond: Double
    public init(inPerSecond: Double, outPerSecond: Double) {
        self.inPerSecond = inPerSecond; self.outPerSecond = outPerSecond
    }
    public static let zero = IORates(inPerSecond: 0, outPerSecond: 0)
}

public struct DiskSpace: Equatable, Sendable {
    public let free: UInt64
    public let total: UInt64
    public init(free: UInt64, total: UInt64) { self.free = free; self.total = total }
    public var usedFraction: Double { total == 0 ? 0 : min(1, Double(total - min(free, total)) / Double(total)) }
}

/// Tổng byte đã đọc / ghi từ lúc khởi động máy (bộ đếm của hệ thống).
public struct ByteTotals: Equatable, Sendable {
    public let read: UInt64
    public let written: UInt64
    public init(read: UInt64, written: UInt64) { self.read = read; self.written = written }
}

/// Toàn bộ số liệu của một lần lấy mẫu.
public struct MetricsSnapshot: Equatable, Sendable {
    public var timestamp: Date
    public var cpuTotal: Double
    public var cores: [CoreUsage]
    public var memory: MemoryUsage
    public var swapUsed: UInt64
    public var memoryFreePercent: Int?
    public var gpu: GPUUsage?
    public var network: IORates      // in = tải xuống, out = tải lên
    public var disk: IORates         // in = đọc, out = ghi
    public var diskSpace: DiskSpace?
    public var temperatures: TemperatureSummary
    public var processes: [ProcessUsage]
    public var fans: [FanReading]
    public var systemPower: Double?   // W, nil khi không đọc được
    public var cpuLoad: CPULoad
    public var networkTotals: SessionTotals
    public var networkInterface: NetworkInterface?
    public var bluetooth: [BluetoothDevice]
    /// Tải trung bình 1 / 5 / 15 phút (số tiến trình chờ chạy); rỗng nếu không đọc được.
    public var loadAverage: [Double]
    public var diskTotals: ByteTotals?
    public var powerRails: PowerRails?
    public var chip: ChipMetrics?
    public var thermalPressure: ThermalPressure?
    public var ssd: SSDHealth?
    public var ports: PortsSnapshot?
    /// Dữ liệu đã đẩy ra swap từ lúc bật máy (trước khi nén).
    public var swapOutBytes: UInt64?
    /// Khoảng thời gian (giây) mà số liệu tiến trình của mẫu này bao phủ; 0 = mẫu này không quét tiến trình.
    public var processSeconds: TimeInterval

    public init(timestamp: Date, cpuTotal: Double, cores: [CoreUsage], memory: MemoryUsage,
                swapUsed: UInt64, memoryFreePercent: Int?, gpu: GPUUsage?, network: IORates,
                disk: IORates, diskSpace: DiskSpace?, temperatures: TemperatureSummary,
                processes: [ProcessUsage], fans: [FanReading] = [], systemPower: Double? = nil,
                cpuLoad: CPULoad? = nil, networkTotals: SessionTotals = SessionTotals(),
                networkInterface: NetworkInterface? = nil, bluetooth: [BluetoothDevice] = [],
                loadAverage: [Double] = [], diskTotals: ByteTotals? = nil, powerRails: PowerRails? = nil,
                chip: ChipMetrics? = nil, thermalPressure: ThermalPressure? = nil, ssd: SSDHealth? = nil,
                ports: PortsSnapshot? = nil, swapOutBytes: UInt64? = nil, processSeconds: TimeInterval = 0) {
        self.timestamp = timestamp; self.cpuTotal = cpuTotal; self.cores = cores
        self.memory = memory; self.swapUsed = swapUsed; self.memoryFreePercent = memoryFreePercent
        self.gpu = gpu; self.network = network; self.disk = disk; self.diskSpace = diskSpace
        self.temperatures = temperatures; self.processes = processes
        self.fans = fans; self.systemPower = systemPower
        self.cpuLoad = cpuLoad ?? CPULoad(user: cpuTotal, system: 0)
        self.networkTotals = networkTotals; self.networkInterface = networkInterface
        self.bluetooth = bluetooth
        self.loadAverage = loadAverage; self.diskTotals = diskTotals; self.powerRails = powerRails
        self.chip = chip; self.thermalPressure = thermalPressure; self.ssd = ssd; self.ports = ports
        self.swapOutBytes = swapOutBytes; self.processSeconds = processSeconds
    }

    /// Áp lực bộ nhớ 0…1 = phần bộ nhớ hệ thống không còn rảnh.
    public var memoryPressure: Double? { memoryFreePercent.map { min(1, max(0, 1 - Double($0) / 100)) } }

    public var alertInputs: AlertInputs {
        AlertInputs(cpuFraction: cpuTotal, memoryFraction: memory.fraction, temperature: temperatures.primary,
                    diskFreeFraction: diskSpace.map { 1 - $0.usedFraction },
                    throttling: thermalPressure?.isThrottling ?? false)
    }
}

/// Một điểm trên biểu đồ lịch sử (gọn hơn snapshot).
public struct HistoryPoint: Identifiable, Equatable, Sendable {
    public var id: Date { timestamp }
    public let timestamp: Date
    public let cpu: Double
    public let cpuSystem: Double
    public let gpu: Double?
    public let memory: Double
    public let temperature: Double?
    public let networkIn: Double
    public let networkOut: Double
    public let diskRead: Double
    public let diskWrite: Double
    public let power: Double?
    public let throttled: Double?
    public let fan: Double?
    /// Áp lực bộ nhớ 0…1 và số byte swap đang dùng.
    public let memoryPressure: Double?
    public let swap: Double?
    /// Hai số này do phần đo mạng ghi vào sau (đo theo nhịp riêng).
    public var latency: Double?
    public var offline: Double?

    public init(_ s: MetricsSnapshot) {
        timestamp = s.timestamp
        cpu = s.cpuTotal
        cpuSystem = s.cpuLoad.system
        gpu = s.gpu?.device
        memory = s.memory.fraction
        temperature = s.temperatures.primary
        networkIn = s.network.inPerSecond
        networkOut = s.network.outPerSecond
        diskRead = s.disk.inPerSecond
        diskWrite = s.disk.outPerSecond
        power = s.systemPower
        throttled = s.thermalPressure.map { $0.isThrottling ? 1 : 0 }
        fan = s.fans.map(\.rpm).max()
        memoryPressure = s.memoryPressure
        swap = Double(s.swapUsed)
    }
}
