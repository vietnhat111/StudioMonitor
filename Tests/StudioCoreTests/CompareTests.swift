@testable import StudioCore
import XCTest

/// Các chỗ lệch tìm được khi đặt cạnh Stats trên Mac Studio M5 Max.
final class CompareTests: XCTestCase {
    func testMemoryUsesBinaryUnits() {
        XCTAssertEqual(Format.memory(38_654_705_664), "36 GB", "máy bán ra ghi 36 GB")
        XCTAssertEqual(Format.bytes(512_000_000_000.0), "512 GB")
        XCTAssertEqual(Format.memory(0), "0 B")
    }

    func testGPUActiveFraction() {
        let states: [(name: String, residency: Int64)] = [("OFF", 750), ("P1", 200), ("P2", 50)]
        XCTAssertEqual(FrequencyTable.activeFraction(states) ?? -1, 0.25, accuracy: 0.0001)
        XCTAssertNil(FrequencyTable.activeFraction([("OFF", 0), ("P1", 0)]))
        let raw = GPUUsage(device: 0, renderer: 0.1, memoryBytes: 5)
        XCTAssertEqual(raw.measured(0.25).device, 0.25); XCTAssertEqual(raw.measured(nil), raw)
    }

    func testShortHeatPeakSurvivesAveraging() {
        func bucket(_ t: Double?) -> HistoryBucket {
            HistoryBucket(time: 0, cpu: 0, cpuSystem: 0, memory: 0, networkIn: 0, networkOut: 0, diskRead: 0, diskWrite: 0,
                          gpu: nil, temperature: t, power: nil)
        }
        let minute = HistoryBucket.average([bucket(30), bucket(30), bucket(45)], time: 0)!
        XCTAssertEqual(minute.temperature, 35); XCTAssertEqual(minute.peakTemperature, 45)
        XCTAssertEqual(HistoryBucket.average([minute, bucket(31)], time: 0)?.peakTemperature, 45, "gom tiếp vẫn giữ đỉnh")
        XCTAssertEqual(RecordLines.decode(RecordLines.encode([minute]), as: HistoryBucket.self), [minute])
        XCTAssertNil(HistoryBucket.average([bucket(nil)], time: 0)?.peakTemperature)
    }
}
