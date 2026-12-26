@testable import StudioCore
import XCTest

final class V16Tests: XCTestCase {
    func testSplitUnit() {
        XCTAssertTrue(Format.splitUnit("42%") == ("42", "%"))
        XCTAssertTrue(Format.splitUnit("1,2 MB/s") == ("1,2", "MB/s"))
        XCTAssertTrue(Format.splitUnit("58°C") == ("58", "°C"))
        XCTAssertTrue(Format.splitUnit("1200") == ("1200", ""))
        XCTAssertTrue(Format.splitUnit("—") == ("—", ""))
        XCTAssertTrue(Format.splitUnit("") == ("", ""))
    }
}

final class MemoryLevelTests: XCTestCase {
    func testMemoryLevelIsLenient() {
        XCTAssertEqual(UsageLevel.forMemory(0.71), .normal)
        XCTAssertEqual(UsageLevel.forMemory(0.86), .warning)
        XCTAssertEqual(UsageLevel.forMemory(0.96), .critical)
        XCTAssertEqual(UsageLevel.forFraction(0.71), .warning)
    }
}

final class StatsParityTests: XCTestCase {
    func testClusterNames() {
        XCTAssertEqual(CoreClusterName.title("Super"), "Siêu xử lý")
        XCTAssertEqual(CoreClusterName.coreTitle("Siêu xử lý"), "Lõi siêu xử lý")
        XCTAssertEqual(CoreClusterName.coreTitle(CoreClusterName.title("")), "Lõi", "không ghi lặp Lõi lõi")
        XCTAssertEqual(InsightEngine.duration(1_080), "18 giờ"); XCTAssertEqual(InsightEngine.duration(61), "1 giờ 1 phút")
        XCTAssertEqual(CoreClusterName.title("Performance"), "Hiệu năng")
        XCTAssertEqual(CoreClusterName.title("Efficiency"), "Tiết kiệm điện")
        XCTAssertEqual(CoreClusterName.title("Weird"), "Weird")
        let m5 = SystemInfo(computerName: "", chip: "", model: "", osVersion: "", performanceCores: 6,
                            efficiencyCores: 12, gpuCores: nil, memoryBytes: 0,
                            performanceClusterName: "Super", efficiencyClusterName: "Performance")
        XCTAssertEqual(m5.coreSummary, "6S + 12P")
        XCTAssertEqual(SystemInfo.unknown.coreSummary, "")
        let old = SystemInfo(computerName: "", chip: "", model: "", osVersion: "", performanceCores: 4,
                             efficiencyCores: 4, gpuCores: nil, memoryBytes: 0)
        XCTAssertEqual(old.coreSummary, "4P + 4E")
    }

    func testSensorGroups() {
        let s = TemperatureClassifier.summarize([
            TemperatureReading(name: "PMU tdie10", celsius: 30),
            TemperatureReading(name: "PMU tdie2", celsius: 28),
            TemperatureReading(name: "PMU2 tdie2", celsius: 29),
            TemperatureReading(name: "NAND CH0 temp", celsius: 25),
            TemperatureReading(name: "PMU tcal", celsius: 50),
            TemperatureReading(name: "PMU tdev1", celsius: 27),
        ])
        XCTAssertEqual(s.groups.map(\.kind), [.cpu, .soc, .ssd])
        XCTAssertEqual(s.groups[0].readings.map(\.name), ["Lõi CPU 2", "Lõi CPU 10"])
        XCTAssertEqual(s.groups[0].readings[0].celsius, 29)
        XCTAssertEqual(s.groups[0].average, 29.5)
        XCTAssertEqual(s.ssd, 25)
    }

    func testPowerRailsAndFanPercent() {
        let r = PowerRails(voltage: 12.04, current: -1, power: 5_000)
        XCTAssertEqual(r.voltage, 12.04)
        XCTAssertNil(r.current)
        XCTAssertNil(r.power)
        XCTAssertTrue(PowerRails(voltage: nil, current: nil, power: nil).isEmpty)
        XCTAssertEqual(FanReading(id: 0, rpm: 1026, minRPM: 1000, maxRPM: 3800).percentOfMax ?? 0, 0.27, accuracy: 0.001)
        XCTAssertNil(FanReading(id: 0, rpm: 1000, minRPM: nil, maxRPM: nil).percentOfMax)
    }

    func testDiskProcessRanking() {
        XCTAssertEqual(ProcessDisk.rate(previous: 0, current: 2_000_000, elapsedNanos: 2_000_000_000), 1_000_000)
        XCTAssertEqual(ProcessDisk.rate(previous: 5, current: 1, elapsedNanos: 1), 0)
        let items = [
            ProcessUsage(pid: 1, name: "a", cpuPercent: 50, memoryBytes: 10, diskBytesPerSecond: 0),
            ProcessUsage(pid: 2, name: "b", cpuPercent: 1, memoryBytes: 1, diskBytesPerSecond: 900),
        ]
        XCTAssertEqual(TopProcesses.rank(items, by: .disk, limit: 1).map(\.pid), [2])
        XCTAssertEqual(TopProcesses.union(items, limit: 1).map(\.pid).sorted(), [1, 2])
        XCTAssertEqual(AppSettings(processSort: "disk").sort, .disk)
        XCTAssertEqual(AppSettings(processSort: "lạ").sort, .cpu)
    }
}
