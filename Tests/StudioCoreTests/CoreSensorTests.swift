@testable import StudioCore
import XCTest

final class CoreSensorTests: XCTestCase {
    func testChipGeneration() {
        XCTAssertEqual(CoreSensorMap.generation(chip: "Apple M5 Max"), 5)
        XCTAssertEqual(CoreSensorMap.generation(chip: "Apple M1"), 1)
        XCTAssertNil(CoreSensorMap.generation(chip: "Intel(R) Core(TM) i7"))
        XCTAssertNil(CoreSensorMap.forChip("Apple M99"))
        for n in 1...5 {
            let m = CoreSensorMap.forChip("Apple M\(n)")
            let all = (m?.high ?? []) + (m?.low ?? []) + (m?.gpu ?? [])
            XCTAssertFalse(all.isEmpty)
            XCTAssertEqual(Set(all).count, all.count, "khoá trùng ở M\(n)")
            XCTAssertTrue(all.allSatisfy { $0.count == 4 })
        }
    }

    /// Số thật chụp từ Stats trên Mac Studio M5: nóng nhất 39,3; cảm biến đế chip chỉ 32.
    func testCoreSensorsWinOverDie() {
        let cores = CoreTemperatures(cpu: [TemperatureReading(name: "Siêu xử lý 4", celsius: 39.3),
                                           TemperatureReading(name: "Hiệu năng 1", celsius: 37.7)],
                                     gpu: [TemperatureReading(name: "GPU 1", celsius: 33.6)])
        let hid = [TemperatureReading(name: "PMU tdie6", celsius: 32), TemperatureReading(name: "PMU tcal", celsius: 52)]
        let s = TemperatureClassifier.summarize(hid, cores: cores)
        XCTAssertEqual(s.primary, 39.3)
        XCTAssertEqual(s.cpuAverage ?? 0, 38.5, accuracy: 0.001)
        XCTAssertEqual(s.gpuMax, 33.6)
        XCTAssertEqual(s.hottest, 39.3, "không tính cảm biến hiệu chuẩn")
        XCTAssertEqual(s.sensorCount, 4)
        XCTAssertEqual(s.groups.map(\.kind), [.cpu, .gpu, .die])
        XCTAssertEqual(s.groups[0].readings.map(\.name), ["Siêu xử lý 4", "Hiệu năng 1"], "giữ thứ tự cụm")
        XCTAssertEqual(s.groups[2].readings[0].name, "Đế chip 6")
        XCTAssertFalse(s.top.contains { $0.name.contains("Hiệu chuẩn") })
    }

    func testMissingKeysAreSkippedAndNumberedInOrder() {
        let map = CoreSensorMap(high: ["A", "B", "C"], low: ["D"], gpu: ["G"])
        let values: [String: Double] = ["A": 40, "B": 0, "C": 42, "D": 38]
        let r = map.readings(highTitle: "Siêu xử lý", lowTitle: "Hiệu năng") { values[$0] }
        XCTAssertEqual(r.cpu.map(\.name), ["Lõi siêu xử lý 1", "Lõi siêu xử lý 2", "Lõi hiệu năng 1"])
        XCTAssertTrue(r.gpu.isEmpty)
        XCTAssertEqual(Format.preciseCelsius(38.94), "38,9°C")
    }

    func testGPUHotterThanCPU() {
        let s = TemperatureClassifier.summarize([], cores: CoreTemperatures(
            cpu: [TemperatureReading(name: "a", celsius: 50)], gpu: [TemperatureReading(name: "GPU 1", celsius: 80)]))
        XCTAssertEqual(s.primary, 80)
        XCTAssertEqual(s.cpuMax, 50)
    }
}
