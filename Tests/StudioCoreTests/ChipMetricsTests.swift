@testable import StudioCore
import XCTest

final class ChipMetricsTests: XCTestCase {
    private func le(_ values: [UInt32]) -> [UInt8] {
        values.flatMap { v in [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 24)] }
    }

    func testParseTableHzAndKHz() {
        // Hz (M1–M3): 600 MHz, 1.2 GHz; cặp (tần số, điện áp)
        XCTAssertEqual(FrequencyTable.parse(le([600_000_000, 700, 1_200_000_000, 900])), [600, 1200])
        // kHz (M4+), có mức 0 bị bỏ
        XCTAssertEqual(FrequencyTable.parse(le([0, 0, 912_000, 700, 4_512_000, 1000])), [912, 4512])
        XCTAssertEqual(FrequencyTable.parse([1, 2, 3]), [])
    }

    func testAverageFrequency() {
        XCTAssertEqual(FrequencyTable.average(residencies: [1, 3], table: [1000, 2000]), 1750)
        XCTAssertEqual(FrequencyTable.average(residencies: [0, 0], table: [1000, 2000]), 0)
        XCTAssertNil(FrequencyTable.average(residencies: [1], table: [1000, 2000]))
        XCTAssertTrue(FrequencyTable.isIdle("IDLE"))
        XCTAssertTrue(FrequencyTable.isIdle("off"))
        XCTAssertFalse(FrequencyTable.isIdle("V0P5"))
    }

    func testPickTable() {
        let tables = ["voltage-states1-sram": [1.0, 2], "voltage-states5-sram": [1.0, 2, 3], "voltage-states8": [1.0, 2, 3, 4]]
        XCTAssertEqual(FrequencyTable.pick(stateCount: 3, preferred: ["voltage-states5-sram"], tables: tables), [1, 2, 3])
        XCTAssertEqual(FrequencyTable.pick(stateCount: 4, preferred: ["voltage-states5-sram"], tables: tables), [1, 2, 3, 4])
        XCTAssertNil(FrequencyTable.pick(stateCount: 7, preferred: [], tables: tables))
    }

    func testEnergyUnits() {
        XCTAssertEqual(EnergyUnit.joules(1500, unit: "mJ"), 1.5)
        XCTAssertEqual(EnergyUnit.joules(2_000_000, unit: "uJ"), 2)
        XCTAssertEqual(EnergyUnit.joules(3_000_000_000, unit: "nJ"), 3)
        XCTAssertNil(EnergyUnit.joules(1, unit: "??"))
        XCTAssertEqual(EnergyUnit.watts(joules: 10, seconds: 2), 5)
        XCTAssertNil(EnergyUnit.watts(joules: 10, seconds: 0))
        XCTAssertEqual(EnergyChannel.classify("CPU Energy"), .cpu)
        XCTAssertEqual(EnergyChannel.classify("DIE_0 CPU Energy"), .cpu)
        XCTAssertEqual(EnergyChannel.classify("GPU Energy"), .gpu)
        XCTAssertEqual(EnergyChannel.classify("ANE0"), .ane)
        XCTAssertEqual(EnergyChannel.classify("DRAM0"), .dram)
        XCTAssertNil(EnergyChannel.classify("GPU SRAM"))
    }

    func testEnergyEstimate() {
        // 60 W trong 60 ô × 60 giây = 60 Wh
        let wh = EnergyEstimate.wattHours(Array(repeating: 60, count: 60) + [nil], slotSeconds: 60)
        XCTAssertEqual(wh ?? 0, 60, accuracy: 1e-9)
        XCTAssertNil(EnergyEstimate.wattHours([nil, nil], slotSeconds: 60))
        XCTAssertEqual(EnergyEstimate.format(1_240), "1.24 kWh")
        XCTAssertEqual(EnergyEstimate.format(350), "350 Wh")
        XCTAssertEqual(EnergyEstimate.format(12.34), "12.3 Wh")
        XCTAssertEqual(HistoryRange.day.slotSeconds(sampleInterval: 2), HistoryRange.day.span / Double(HistoryRange.day.slotCount))
        XCTAssertEqual(HistoryRange.tenMinutes.slotSeconds(sampleInterval: 2), 2)
    }

    func testFanNames() {
        let id = [UInt8](repeating: 0, count: 4) + Array("Left side".utf8) + [0, 0, 0]
        XCTAssertEqual(FanNames.parseID(id), "Left side")
        XCTAssertNil(FanNames.parseID([0, 0, 0, 0, 0]))
        XCTAssertEqual(FanNames.title(index: 1, count: 2, smcName: "Left side"), "Quạt trái")
        XCTAssertEqual(FanNames.title(index: 1, count: 2, smcName: nil), "Quạt phải")
        XCTAssertEqual(FanNames.title(index: 0, count: 1, smcName: nil), "Quạt")
        XCTAssertEqual(FanNames.title(index: 2, count: 3, smcName: "Main"), "Quạt 3")
        XCTAssertEqual(FanReading(id: 0, rpm: 1, minRPM: nil, maxRPM: nil).name, "Quạt 1")
    }

    func testFormatFrequencyAndChip() {
        XCTAssertEqual(Format.frequency(3_850), "3.85 GHz")
        XCTAssertEqual(Format.frequency(850), "850 MHz")
        XCTAssertEqual(Format.frequency(nil), "—")
        XCTAssertEqual(Format.preciseWatts(0.42), "0.42 W")
        XCTAssertEqual(Format.preciseWatts(12.34), "12.3 W")
        XCTAssertTrue(ChipMetrics().isEmpty)
        let m = ChipMetrics(clusters: [ClusterFrequency(name: "a", mhz: 0, maxMHz: 4000),
                                       ClusterFrequency(name: "b", mhz: 2000, maxMHz: 3000)])
        XCTAssertEqual(m.cpuMHz, 2000)
        XCTAssertEqual(m.clusters[1].fraction, 2000.0 / 3000.0, accuracy: 1e-9)
        XCTAssertTrue(AppSettings.decode(Data("{}".utf8)).chipMetrics)
    }
}
