import XCTest
@testable import StudioCore

final class V12Tests: XCTestCase {
    func testCPULoadSplit() {
        let a = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        let b = CPUTicks(user: 20, system: 10, idle: 60, nice: 10)
        let l = CPUUsage.load(previous: a, current: b)
        XCTAssertEqual(l.user, 0.3, accuracy: 1e-9)
        XCTAssertEqual(l.system, 0.1, accuracy: 1e-9)
        XCTAssertEqual(l.total, 0.4, accuracy: 1e-9)
        XCTAssertEqual(CPUUsage.load(previous: b, current: a), .zero)
    }

    func testSensorNames() {
        XCTAssertEqual(SensorNames.pretty("PMU tdie3"), "Nhân CPU 3")
        XCTAssertEqual(SensorNames.pretty("PMU tdev1"), "SoC 1")
        XCTAssertEqual(SensorNames.pretty("NAND CH0 temp"), "SSD")
        XCTAssertEqual(SensorNames.pretty("gas gauge battery"), "Pin")
        XCTAssertEqual(SensorNames.pretty("Something"), "Something")
    }

    func testTopSensorsDedupedAndSorted() {
        let s = TemperatureClassifier.summarize([
            TemperatureReading(name: "PMU tdie1", celsius: 40),
            TemperatureReading(name: "PMU2 tdie1", celsius: 45),
            TemperatureReading(name: "NAND CH0 temp", celsius: 30),
        ])
        XCTAssertEqual(s.top.map(\.name), ["Nhân CPU 1", "SSD"])
        XCTAssertEqual(s.top.first?.celsius, 45)
    }

    func testSessionTotalsIgnoreReset() {
        var t = SessionTotals()
        t.add(inCounter: 100, outCounter: 50)
        t.add(inCounter: 300, outCounter: 80)
        t.add(inCounter: 10, outCounter: 5)     // reset
        t.add(inCounter: 30, outCounter: 15)
        XCTAssertEqual(t.inBytes, 220)
        XCTAssertEqual(t.outBytes, 40)
    }

    func testUptime() {
        XCTAssertEqual(Uptime.describe(93_784), "1 ngày 2 giờ")
        XCTAssertEqual(Uptime.describe(3_720), "1 giờ 2 phút")
        XCTAssertEqual(Uptime.describe(300), "5 phút")
    }

    func testProcessUnion() {
        let items = [
            ProcessUsage(pid: 1, name: "cpu", cpuPercent: 90, memoryBytes: 1),
            ProcessUsage(pid: 2, name: "mem", cpuPercent: 1, memoryBytes: 900),
            ProcessUsage(pid: 3, name: "x", cpuPercent: 0, memoryBytes: 0),
        ]
        XCTAssertEqual(Set(TopProcesses.union(items, limit: 1).map(\.pid)), [1, 2])
    }

    func testMenuBarVisuals() {
        let snap = MetricsSnapshot(
            timestamp: Date(), cpuTotal: 0.95, cores: [],
            memory: MemoryUsage(total: 100, used: 50, app: 0, wired: 0, compressed: 0, cached: 0),
            swapUsed: 0, memoryFreePercent: nil, gpu: nil, network: .zero, disk: .zero, diskSpace: nil,
            temperatures: .unavailable, processes: [])
        XCTAssertEqual(MenuBarContentBuilder.content(for: .cpu, snapshot: snap, history: [], showGraph: true).level,
                       .critical)
        XCTAssertEqual(MenuBarContentBuilder.content(for: .memory, snapshot: snap, history: [], showGraph: true).visual,
                       .ring(0.5))
        XCTAssertEqual(MenuBarContentBuilder.content(for: .memory, snapshot: snap, history: [], showGraph: false).visual,
                       .none)
        XCTAssertEqual(MenuBarContentBuilder.content(for: .fan, snapshot: snap, history: [], showGraph: true).visual,
                       .symbol("fan"))
    }

    func testSettingsColoredDefaultAndMigration() {
        XCTAssertTrue(AppSettings.decode(#"{"menuBarGraphs": false}"#.data(using: .utf8)).menuBarColored)
        XCTAssertFalse(AppSettings.decode(#"{"menuBarColored": false}"#.data(using: .utf8)).menuBarColored)
    }

    func testPeak() {
        let snap = MetricsSnapshot(
            timestamp: Date(), cpuTotal: 0.3, cores: [], memory: .zero, swapUsed: 0, memoryFreePercent: nil,
            gpu: nil, network: IORates(inPerSecond: 500, outPerSecond: 1), disk: .zero, diskSpace: nil,
            temperatures: .unavailable, processes: [])
        XCTAssertEqual(HistoryStats.peak([HistoryPoint(snap)]) { $0.networkIn }, 500)
        XCTAssertEqual(HistoryStats.peak([]) { $0.cpu }, 0)
    }
}
