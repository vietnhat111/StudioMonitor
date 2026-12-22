import Foundation
import StudioCore

/// Số liệu giả, cố định, để chụp ảnh giao diện trên máy build (không phụ thuộc máy thật).
enum SampleData {
    static let info = SystemInfo(computerName: "Mac Studio của Nhật", chip: "Apple M5 Max", model: "Mac17,1",
                                 osVersion: "macOS 26.2", performanceCores: 6, efficiencyCores: 12,
                                 gpuCores: 40, memoryBytes: 64_000_000_000,
                                 performanceClusterName: "Super", efficiencyClusterName: "Performance")

    static let historyCount = MonitorDefaults.historyCapacity

    private static func wave(_ i: Int, _ period: Double, _ base: Double, _ amp: Double) -> Double {
        base + amp * sin(Double(i) / period) + amp * 0.35 * sin(Double(i) / (period / 3.7))
    }

    static func snapshot(at i: Int, base: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> MetricsSnapshot {
        let cpu = min(0.95, max(0.02, wave(i, 18, 0.22, 0.14)))
        let cores = (0..<18).map { c -> CoreUsage in
            let kind: CoreKind = c < 6 ? .performance : .efficiency
            let f = min(1, max(0, wave(i + c * 7, 9, c < 6 ? 0.18 : 0.32, 0.2)))
            return CoreUsage(id: c, kind: kind, fraction: f)
        }
        let total: UInt64 = 64_000_000_000
        let used = UInt64(Double(total) * min(0.9, max(0.3, wave(i, 60, 0.62, 0.05))))
        let memory = MemoryUsage(total: total, used: used, app: UInt64(Double(used) * 0.6),
                                 wired: UInt64(Double(used) * 0.18), compressed: UInt64(Double(used) * 0.22),
                                 cached: 9_800_000_000)
        let netIn = max(0, wave(i, 6, 1_200_000, 1_100_000))
        let netOut = max(0, wave(i + 11, 8, 260_000, 240_000))
        let coreTemps: [(String, Double)] = (1...12).map { ("PMU tdie\($0)", 50.0 + Double(($0 * 7) % 11)) }
        let otherTemps: [(String, Double)] = [("PMU tdev1", 47.0), ("PMU tdev2", 44.0), ("PMU tdev3", 45.5),
                                              ("NAND CH0 temp", 38.0), ("PMU tcal", 51.0)]
        let temps = (coreTemps + otherTemps)
            .map { TemperatureReading(name: $0.0, celsius: $0.1 + wave(i, 25, 0, 3)) }
        var totals = SessionTotals()
        totals.add(inCounter: 0, outCounter: 0)
        totals.add(inCounter: 3_400_000_000, outCounter: 820_000_000)
        return MetricsSnapshot(
            timestamp: base.addingTimeInterval(Double(i) * MonitorDefaults.sampleInterval),
            cpuTotal: cpu, cores: cores, memory: memory, swapUsed: 0, memoryFreePercent: 58,
            gpu: GPUUsage(device: min(1, max(0, wave(i, 14, 0.35, 0.25))), renderer: 0.28,
                          memoryBytes: 4_200_000_000),
            network: IORates(inPerSecond: netIn, outPerSecond: netOut),
            disk: IORates(inPerSecond: max(0, wave(i, 5, 40_000_000, 38_000_000)),
                          outPerSecond: max(0, wave(i + 3, 7, 18_000_000, 17_000_000))),
            diskSpace: DiskSpace(free: 612_000_000_000, total: 1_995_000_000_000),
            temperatures: TemperatureClassifier.summarize(temps),
            processes: processes,
            fans: [FanReading(id: 0, rpm: 1_040 + wave(i, 30, 0, 40), minRPM: 1_000, maxRPM: 3_800,
                              name: "Quạt trái"),
                   FanReading(id: 1, rpm: 1_030 + wave(i, 30, 0, 40), minRPM: 1_000, maxRPM: 3_800,
                              name: "Quạt phải")],
            systemPower: max(8, wave(i, 18, 48, 22)),
            cpuLoad: CPULoad(user: cpu * 0.7, system: cpu * 0.3),
            networkTotals: totals,
            networkInterface: NetworkInterface(name: "en0", ipv4: "192.168.1.24"),
            bluetooth: bluetooth,
            loadAverage: [2.27, 2.29, 2.14],
            diskTotals: ByteTotals(read: 242_410_000_000, written: 197_820_000_000),
            powerRails: PowerRails(voltage: 12.04, current: 1.2, power: 14.45),
            chip: ChipMetrics(clusters: [ClusterFrequency(name: "Siêu nhân", mhz: 3_120, maxMHz: 4_600),
                                         ClusterFrequency(name: "Hiệu năng", mhz: 1_850, maxMHz: 3_900)],
                              gpuMHz: 980, gpuMaxMHz: 1_600, cpuPower: 6.4, gpuPower: 3.1, anePower: 0, dramPower: 0.9))
    }

    static let processes: [ProcessUsage] = [
        ProcessUsage(pid: getpid(), name: "Studio Monitor", cpuPercent: 1.2, memoryBytes: 64_000_000),
        ProcessUsage(pid: 501, name: "Xcode", cpuPercent: 84.3, memoryBytes: 3_900_000_000, diskBytesPerSecond: 12_400_000),
        ProcessUsage(pid: 502, name: "Google Chrome Helper (Renderer)", cpuPercent: 22.8, memoryBytes: 1_250_000_000),
        ProcessUsage(pid: 503, name: "WindowServer", cpuPercent: 12.1, memoryBytes: 860_000_000),
        ProcessUsage(pid: 504, name: "Final Cut Pro", cpuPercent: 9.4, memoryBytes: 5_400_000_000, diskBytesPerSecond: 38_000_000),
        ProcessUsage(pid: 505, name: "kernel_task", cpuPercent: 6.2, memoryBytes: 2_100_000_000, diskBytesPerSecond: 2_100_000),
        ProcessUsage(pid: 506, name: "Parallels Desktop", cpuPercent: 3.3, memoryBytes: 8_200_000_000),
    ]

    static let bluetooth: [BluetoothDevice] = [
        BluetoothDevice(name: "Magic Mouse", kind: .mouse, levels: [BatteryLevel(label: nil, percent: 14)]),
        BluetoothDevice(name: "AirPods Pro của Nhật", kind: .headphones, levels: [
            BatteryLevel(label: "Trái", percent: 82), BatteryLevel(label: "Phải", percent: 79),
            BatteryLevel(label: "Hộp sạc", percent: 46)]),
        BluetoothDevice(name: "Magic Keyboard", kind: .keyboard, levels: [BatteryLevel(label: nil, percent: 63)]),
    ]

    /// Một tuần bucket theo phút, có hai khoảng trống (máy ngủ) để thấy biểu đồ ngắt đoạn.
    static var buckets: [HistoryBucket] {
        let end = latest.timestamp.timeIntervalSince1970
        let count = Int(HistoryRetention.keep / HistoryRetention.bucketWidth)
        return (0..<count).compactMap { k -> HistoryBucket? in
            let t = end - Double(count - k) * HistoryRetention.bucketWidth
            let hourOfDay = Int(t / 3_600) % 24
            if (1...6).contains(hourOfDay) && (k / 1_440) % 3 == 0 { return nil }  // ngủ đêm
            let day = sin(Double(k) / 1_440 * 2 * .pi)
            let cpu = min(0.95, max(0.02, 0.25 + 0.15 * day + 0.08 * sin(Double(k) / 37)))
            return HistoryBucket(time: t, cpu: cpu, cpuSystem: cpu * 0.3, memory: 0.6 + 0.08 * day,
                                 networkIn: max(0, 900_000 + 800_000 * sin(Double(k) / 53)),
                                 networkOut: max(0, 200_000 + 180_000 * sin(Double(k) / 71)),
                                 diskRead: max(0, 20_000_000 + 18_000_000 * sin(Double(k) / 29)),
                                 diskWrite: max(0, 9_000_000 + 8_000_000 * sin(Double(k) / 41)),
                                 gpu: min(1, max(0, 0.3 + 0.25 * sin(Double(k) / 90))),
                                 temperature: 50 + 9 * day + 3 * sin(Double(k) / 23),
                                 power: max(8, 40 + 20 * day + 8 * sin(Double(k) / 31)))
        }
    }

    static var history: [HistoryPoint] {
        (0..<historyCount).map { HistoryPoint(snapshot(at: $0)) }
    }

    static var latest: MetricsSnapshot { snapshot(at: historyCount - 1) }
}
