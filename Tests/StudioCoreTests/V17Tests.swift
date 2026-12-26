@testable import StudioCore
import XCTest

final class V17Tests: XCTestCase {
    func testTemperatureSource() {
        let t = TemperatureClassifier.summarize([], cores: CoreTemperatures(
            cpu: [TemperatureReading(name: "a", celsius: 40), TemperatureReading(name: "b", celsius: 50)],
            gpu: [TemperatureReading(name: "GPU 1", celsius: 60)]))
        XCTAssertEqual(TemperatureSource.allCases.map { $0.value(t) }, [60, 50, 45, 60])
        let onlySSD = TemperatureClassifier.summarize([TemperatureReading(name: "NAND CH0 temp", celsius: 30)])
        XCTAssertEqual(TemperatureSource.gpuHottest.value(onlySSD), 30, "thiếu cảm biến thì không để trống")
        XCTAssertEqual(AppSettings.decode(Data(#"{"menuBarTemperature":"cpuAverage"}"#.utf8)).temperatureSource, .cpuAverage)
        XCTAssertEqual(AppSettings.decode(Data(#"{"menuBarTemperature":"lạ"}"#.utf8)).temperatureSource, .hottest)
        XCTAssertEqual(AppSettings.decode(Data("{}".utf8)).temperatureSource, .hottest)
    }

    func testM5EnergyRails() {
        for name in ["PCPU", "MCPU0", "MCPU1"] { XCTAssertEqual(EnergyChannel.classify(name), .cpuCluster) }
        for name in ["PCPM", "MCPM0", "PACC_0", "PCPU0 SRAM"] { XCTAssertNil(EnergyChannel.classify(name), name) }
        XCTAssertEqual(EnergyChannel.classify("CPU Energy"), .cpu)
    }

    func testBandwidth() {
        XCTAssertEqual(BinHistogram.average([("1GB/s", 50), ("8 GB/s", 50)], unit: "GB/s"), 4)
        XCTAssertNil(BinHistogram.average([("1GB/s", 50), ("8W", 50)], unit: "GB/s"))
        let max = MemoryBandwidth.make([("AMCC RD+WR", 99), ("PACC0 RD+WR", 4), ("MACC1 RD+WR", 2), ("AGX RD+WR", 10),
                                        ("AVE0 RD+WR", 1), ("AGX RD", 7)])
        XCTAssertEqual(max, MemoryBandwidth(total: 17, cpu: 6, gpu: 10))
        let ultra = MemoryBandwidth.make([("AMCC0 RD+WR", 30), ("AMCC1 RD+WR", 20), ("AGX RD+WR", 10)])
        XCTAssertEqual(ultra?.total, 50)
        XCTAssertNil(MemoryBandwidth.make([]))
        XCTAssertEqual(MemoryBandwidth.format(4.25), "4,2 GB/s")
        XCTAssertEqual(MemoryBandwidth.format(120.4), "120 GB/s")
    }

    func testVietnameseNumbersAndNames() {
        XCTAssertEqual(Format.decimal(1234.5, 1), "1234,5")
        XCTAssertEqual(USBSpeed.describe(12), "12 Mb/s")
        XCTAssertEqual(USBSpeed.describe(1.5), "1,5 Mb/s")
        XCTAssertEqual(CoreClusterName.title("Super"), "Siêu xử lý")
        let m5 = SystemInfo(computerName: "", chip: "", model: "", osVersion: "", performanceCores: 6, efficiencyCores: 12,
                            gpuCores: nil, memoryBytes: 0, performanceClusterName: "Super", efficiencyClusterName: "Performance")
        XCTAssertEqual(m5.coreText, "6 lõi siêu xử lý + 12 lõi hiệu năng")
    }

    func testCSVKeepsDot() {
        let b = HistoryBucket(time: 0, cpu: 0.125, cpuSystem: 0, memory: 0, networkIn: 0, networkOut: 0, diskRead: 0,
                              diskWrite: 0, gpu: nil, temperature: nil, power: nil)
        XCTAssertTrue(HistoryCSV.make([b]).contains("12.5"))
    }
}
