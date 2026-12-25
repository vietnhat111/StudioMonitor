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
        let dieTemps: [(String, Double)] = (1...12).map { ("PMU tdie\($0)", 40.0 + Double(($0 * 7) % 11)) }
        let otherTemps: [(String, Double)] = [("PMU tdev1", 47.0), ("PMU tdev2", 44.0), ("PMU tdev3", 45.5),
                                              ("NAND CH0 temp", 38.0), ("PMU tcal", 51.0)]
        let temps = (dieTemps + otherTemps)
            .map { TemperatureReading(name: $0.0, celsius: $0.1 + wave(i, 25, 0, 3)) }
        var totals = SessionTotals()
        totals.add(inCounter: 0, outCounter: 0)
        totals.add(inCounter: 3_400_000_000, outCounter: 820_000_000)
        return MetricsSnapshot(
            timestamp: base.addingTimeInterval(Double(i) * MonitorDefaults.sampleInterval),
            cpuTotal: cpu, cores: cores, memory: memory, swapUsed: UInt64(max(0, wave(i, 70, 900_000_000, 500_000_000))),
            memoryFreePercent: Int(wave(i, 40, 62, 8)),
            gpu: GPUUsage(device: min(1, max(0, wave(i, 14, 0.35, 0.25))), renderer: 0.28,
                          memoryBytes: 4_200_000_000),
            network: IORates(inPerSecond: netIn, outPerSecond: netOut),
            disk: IORates(inPerSecond: max(0, wave(i, 5, 40_000_000, 38_000_000)),
                          outPerSecond: max(0, wave(i + 3, 7, 18_000_000, 17_000_000))),
            diskSpace: DiskSpace(free: 612_000_000_000, total: 1_995_000_000_000),
            temperatures: TemperatureClassifier.summarize(temps, cores: coreTemps(cpu)),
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
            chip: ChipMetrics(clusters: [ClusterFrequency(name: "Siêu xử lý", mhz: 3_120, maxMHz: 4_600),
                                         ClusterFrequency(name: "Hiệu năng", mhz: 1_850, maxMHz: 3_900)],
                              gpuMHz: 980, gpuMaxMHz: 1_600, cpuPower: 6.4, gpuPower: 3.1, anePower: 0, dramPower: 0.9,
                              bandwidth: MemoryBandwidth(total: 41.5, cpu: 12.2, gpu: 24.8)),
            thermalPressure: .nominal, ssd: ssd, ports: ports, swapOutBytes: 3_200_000_000)
    }

    static let processes: [ProcessUsage] = [
        ProcessUsage(pid: getpid(), name: "Studio Monitor", cpuPercent: 1.2, memoryBytes: 64_000_000),
        ProcessUsage(pid: 501, name: "Xcode", cpuPercent: 84.3, memoryBytes: 3_900_000_000, diskBytesPerSecond: 12_400_000, watts: 3.4, gpuPercent: 4.2),
        ProcessUsage(pid: 502, name: "Google Chrome Helper (Renderer)", cpuPercent: 22.8, memoryBytes: 1_250_000_000),
        ProcessUsage(pid: 503, name: "WindowServer", cpuPercent: 12.1, memoryBytes: 860_000_000, gpuPercent: 16.8),
        ProcessUsage(pid: 504, name: "Final Cut Pro", cpuPercent: 9.4, memoryBytes: 5_400_000_000, diskBytesPerSecond: 38_000_000, watts: 0.62, gpuPercent: 24.5),
        ProcessUsage(pid: 505, name: "kernel_task", cpuPercent: 6.2, memoryBytes: 2_100_000_000, diskBytesPerSecond: 2_100_000),
        ProcessUsage(pid: 506, name: "Parallels Desktop", cpuPercent: 3.3, memoryBytes: 8_200_000_000),
    ]

    private static func coreTemps(_ load: Double) -> CoreTemperatures {
        CoreSensorMap.forChip("Apple M5 Max")?.readings(highTitle: "Siêu xử lý", lowTitle: "Hiệu năng") { key in
            let spread = Double(key.utf8.reduce(0) { $0 + Int($1) } % 17) / 5
            return (key.hasPrefix("Tg") ? 48 : 54) + spread + load * 12
        } ?? CoreTemperatures()
    }

    /// SSD mẫu: đã dùng 4%, ghi 38 TB.
    static let ssd: SSDHealth? = {
        var log = [UInt8](repeating: 0, count: SSDHealth.logSize)
        log[1] = 0x38; log[2] = 0x01; log[3] = 100; log[4] = 99; log[5] = 4
        func put(_ value: UInt64, at offset: Int) {
            for i in 0..<8 { log[offset + i] = UInt8(truncatingIfNeeded: value >> (8 * UInt64(i))) }
        }
        put(121_000_000, at: 32); put(74_000_000, at: 48); put(212, at: 112); put(940, at: 128); put(3, at: 144)
        return SSDHealth(name: "APPLE SSD AP2048Z", log: log)
    }()

    static let ports = PortsSnapshot(
        usb: [USBDevice(id: 1, name: "Samsung T7", vendor: "Samsung", mbps: 480, isHub: false, isStorage: true),
              USBDevice(id: 2, name: "SanDisk Extreme Pro", vendor: "SanDisk", mbps: 10_000, isHub: false, isStorage: true),
              USBDevice(id: 3, name: "USB Audio", vendor: "Focusrite", mbps: 480, isHub: false, isStorage: false),
              USBDevice(id: 4, name: "USB3 Hub", vendor: "CalDigit", mbps: 10_000, isHub: true, isStorage: false)],
        thunderbolt: [ThunderboltPort(id: "a", number: "1", isConnected: true, speed: "40 Gb/s", devices: ["CalDigit TS4"]),
                      ThunderboltPort(id: "b", number: "2", isConnected: false, speed: "Up to 120 Gb/s", devices: [])])

    static let runaways: (active: [RunawayApp], past: [RunawayApp]) = {
        let now = latest.timestamp.timeIntervalSince1970
        return ([RunawayApp(time: now - 2_700, end: now, name: "Google Chrome", path: "/Applications/Google Chrome.app", cores: 1.6)],
                [RunawayApp(time: now - 95_000, end: now - 90_200, name: "node", path: nil, cores: 1.0)])
    }()

    static let spikes: [SpikeEpisode] = {
        let now = latest.timestamp.timeIntervalSince1970
        return [
            SpikeEpisode(time: now - 5_400, end: now - 4_980, reasons: [.cpu, .temperature], peakCPU: 0.92, peakTemperature: 88,
                         peakFanRPM: 1_420, peakPower: 142, apps: [SpikeApp(name: "Xcode", cores: 13.6), SpikeApp(name: "Google Chrome", cores: 0.8)]),
            SpikeEpisode(time: now - 90_000, end: now - 89_100, reasons: [.gpu, .fan], peakCPU: 0.31, peakGPU: 0.98, peakTemperature: 84,
                         peakFanRPM: 2_150, peakPower: 176, apps: [SpikeApp(name: "Final Cut Pro", cores: 3.1)],
                         gpuApps: [SpikeApp(name: "Final Cut Pro", cores: 0.82)]),
            SpikeEpisode(time: now - 172_000, end: now - 171_940, reasons: [.gpu], peakCPU: 0.12, peakGPU: 0.81, peakTemperature: 66,
                         peakFanRPM: 1_040, peakPower: 71, apps: [SpikeApp(name: "Ollama", cores: 0.6)],
                         gpuApps: [SpikeApp(name: "Ollama", cores: 0.74)]),
            SpikeEpisode(time: now - 260_000, end: now - 259_970, reasons: [.cpu], peakCPU: 0.58, peakTemperature: 71,
                         peakFanRPM: 1_050, peakPower: 64),
        ]
    }()

    static let appUsage: [AppUsagePeriod: [AppUsageTotal]] = {
        let today = [("Xcode", 5_400.0, 14.2), ("Google Chrome", 2_900.0, 5.1), ("Final Cut Pro", 1_250.0, 2.6),
                     ("Parallels Desktop", 760.0, 1.1), ("Zalo", 95.0, 0.1)]
            .map { AppUsageTotal(name: $0.0, path: nil, cpuSeconds: $0.1, wattHours: $0.2) }
        return [.today: today, .week: today]
    }()

    static let aiModel = LocalAIModel(engine: .ollama, key: "gemma3:27b", name: "gemma3:27b", bytes: 17_400_000_000,
                                      contextLength: 8_192, detail: "27.4B · Q4_K_M")
    static let aiEngines: [AIEngine: AIEngineState] = [.ollama: .online([aiModel]), .lmStudio: .offline]
    static let aiResults = [AISpeedResult(time: latest.timestamp.timeIntervalSince1970 - 600, engine: .ollama,
                                          model: "gemma3:27b", tokensPerSecond: 31.4, tokens: 128)]

    static let network: NetworkHealth = {
        let now = latest.timestamp.timeIntervalSince1970
        return NetworkHealth(
            probes: (0..<30).map { NetworkProbe(time: now - Double(30 - $0) * 10, latency: 11 + 3 * sin(Double($0) * 1.7)) },
            outages: [NetworkOutage(time: now - 364, end: now - 348, cause: .internet),
                      NetworkOutage(time: now - 114_000, end: now - 113_280, cause: .internet),
                      NetworkOutage(time: now - 301_000, end: now - 300_955, cause: .link)],
            details: NetworkDetails(router: "192.168.1.1", dns: ["192.168.1.1", "1.1.1.1"], wiredSpeed: 10_000_000_000,
                                    wifi: WiFiInfo(rssi: -52, noise: -92, channel: 149, bandCode: 2, widthCode: 4, megabits: 1_200,
                                                   securityCode: 13, phyCode: 6)))
    }()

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
            // Hai đợt giảm tốc mẫu: hôm qua 6 phút, 3 ngày trước 2 phút.
            let ago = count - k
            let throttled = (1_500..<1_506).contains(ago) || (4_400..<4_402).contains(ago)
            return HistoryBucket(time: t, cpu: throttled ? 0.93 : cpu, cpuSystem: cpu * 0.3, memory: 0.6 + 0.08 * day,
                                 networkIn: max(0, 900_000 + 800_000 * sin(Double(k) / 53)),
                                 networkOut: max(0, 200_000 + 180_000 * sin(Double(k) / 71)),
                                 diskRead: max(0, 20_000_000 + 18_000_000 * sin(Double(k) / 29)),
                                 diskWrite: max(0, 9_000_000 + 8_000_000 * sin(Double(k) / 41)),
                                 gpu: min(1, max(0, 0.3 + 0.25 * sin(Double(k) / 90))),
                                 temperature: throttled ? 103 : 50 + 9 * day + 3 * sin(Double(k) / 23),
                                 power: max(8, 40 + 20 * day + 8 * sin(Double(k) / 31)),
                                 throttled: throttled ? 0.8 : 0, fan: throttled ? 3_600 : 1_050,
                                 memoryPressure: 0.38 + 0.12 * day, swap: 900_000_000 + 700_000_000 * day,
                                 latency: 11 + 4 * sin(Double(k) / 17), offline: (1_900..<1_912).contains(ago) ? 1 : 0)
        }
    }

    static var history: [HistoryPoint] {
        (0..<historyCount).map { i in
            var p = HistoryPoint(snapshot(at: i))
            let lost = (118..<126).contains(i)
            p.offline = lost ? 1 : 0
            p.latency = lost ? nil : (i == 210 ? 180 : max(3, wave(i, 5, 11, 3)))
            return p
        }
    }

    static var latest: MetricsSnapshot { snapshot(at: historyCount - 1) }
}
