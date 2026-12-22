@testable import StudioCore
import XCTest

final class HardwareTests: XCTestCase {
    private func bucket(_ minute: Int, throttled: Double?, cpu: Double = 0.9, write: Double = 0) -> HistoryBucket {
        HistoryBucket(time: Double(minute) * 60, cpu: cpu, cpuSystem: 0, memory: 0, networkIn: 0, networkOut: 0,
                      diskRead: 0, diskWrite: write, gpu: 0.1, temperature: 90 + Double(minute), power: nil,
                      throttled: throttled, fan: 2000)
    }

    func testThermalPressure() {
        XCTAssertEqual(ThermalPressure(state: 0), .nominal)
        XCTAssertNil(ThermalPressure(state: 9))
        XCTAssertFalse(ThermalPressure.moderate.isThrottling)
        XCTAssertTrue(ThermalPressure.heavy.isThrottling)
    }

    func testThrottleEpisodes() {
        let r = ThrottleReport.make([bucket(1, throttled: 1), bucket(2, throttled: 0.5), bucket(3, throttled: 0),
                                     bucket(20, throttled: 0.25, cpu: 0.1), bucket(21, throttled: nil)])
        XCTAssertEqual(r.totalSeconds, 105)
        XCTAssertEqual(r.trackedMinutes, 4)
        XCTAssertEqual(r.episodes.map(\.start), [1200, 60], "mới nhất trước")
        XCTAssertEqual(r.episodes[1].seconds, 90)
        XCTAssertEqual(r.episodes[1].peakTemperature, 92)
        XCTAssertEqual(r.episodes[1].cause, "CPU tải cao")
        XCTAssertEqual(r.episodes[0].cause, "Tải không cao, kiểm tra thông gió")
        XCTAssertEqual(ThrottleReport.make([]), .empty)
        XCTAssertEqual(ThrottleReport.duration(45), "45 giây")
        XCTAssertEqual(ThrottleReport.duration(600), "10 phút")
    }

    func testOldHistoryStillReads() throws {
        let old = try JSONDecoder().decode(HistoryBucket.self, from: Data(#"{"t":60,"c":0.5,"p":20}"#.utf8))
        XCTAssertNil(old.throttled)
        XCTAssertNil(old.fan)
        let again = try JSONDecoder().decode(HistoryBucket.self, from: JSONEncoder().encode(bucket(1, throttled: 0.5)))
        XCTAssertEqual(again, bucket(1, throttled: 0.5))
    }

    func testThrottleAlert() {
        let t = AlertThresholds()
        XCTAssertTrue(AlertEvaluator.isOver(.throttling, AlertInputs(cpuFraction: 0, memoryFraction: 0, temperature: nil,
                                                                     throttling: true), t))
        XCTAssertFalse(AlertEvaluator.isOver(.throttling, AlertInputs(cpuFraction: 1, memoryFraction: 0, temperature: nil), t))
    }

    private func smart(used: UInt8, writtenUnits: UInt64) -> [UInt8] {
        var log = [UInt8](repeating: 0, count: 512)
        log[1] = UInt8(308 & 0xFF); log[2] = UInt8(308 >> 8)   // 308 K = 35 °C
        log[3] = 100; log[4] = 99; log[5] = used
        for i in 0..<8 { log[48 + i] = UInt8(writtenUnits >> (8 * UInt64(i)) & 0xFF) }
        log[128] = 132
        return log
    }

    func testSMARTParsing() throws {
        // Số liệu thật từ smartctl: 24.058.076 đơn vị = 12,3 TB.
        let h = try XCTUnwrap(SSDHealth(name: "SSD", log: smart(used: 1, writtenUnits: 24_058_076)))
        XCTAssertEqual(h.temperature, 35)
        XCTAssertEqual(h.lifeLeftPercent, 99)
        XCTAssertEqual(h.bytesWritten / 1e12, 12.3, accuracy: 0.05)
        XCTAssertEqual(h.powerOnHours, 132)
        XCTAssertFalse(h.needsAttention)
        XCTAssertNil(SSDHealth(name: "x", log: [1, 2]))
        XCTAssertNil(SSDHealth(name: "x", log: [UInt8](repeating: 0, count: 512)))
    }

    func testLifespan() throws {
        let new = try XCTUnwrap(SSDHealth(name: "SSD", log: smart(used: 1, writtenUnits: 1_000_000)))
        XCTAssertEqual(SSDLifespan.forecast(new, dailyWrites: 1e9), .tooEarly)
        // 10% sau 51,2 TB → chịu được 512 TB, còn 460,8 TB; ghi 126,2 GB/ngày → 10 năm.
        let old = try XCTUnwrap(SSDHealth(name: "SSD", log: smart(used: 10, writtenUnits: 100_000_000)))
        XCTAssertEqual(SSDLifespan.forecast(old, dailyWrites: nil), .needsHistory)
        guard case .years(let y) = SSDLifespan.forecast(old, dailyWrites: 460.8e12 / 3650) else { return XCTFail("thiếu dự báo") }
        XCTAssertEqual(y, 10, accuracy: 0.001)
        XCTAssertEqual(SSDLifespan.describe(.years(10)), "Khoảng 10 năm")
        XCTAssertEqual(SSDLifespan.describe(.years(50)), "Trên 50 năm")
        XCTAssertNil(SSDLifespan.dailyWrites([bucket(1, throttled: nil)]))
        XCTAssertEqual(SSDLifespan.dailyWrites((0..<1440).map { bucket($0, throttled: nil, write: 1000) }), 86_400_000)
    }

    func testElectricity() {
        XCTAssertEqual(ElectricityCost.cost(wattHours: 2_000, price: 2_894), 5_788)
        XCTAssertEqual(ElectricityCost.monthly(watts: 100, price: 1_000), 72_000)
        XCTAssertNil(ElectricityCost.cost(wattHours: nil, price: 1))
        XCTAssertEqual(ElectricityCost.format(1_234_567.4), "1.234.567 đ")
        XCTAssertEqual(ElectricityCost.format(950), "950 đ")
        XCTAssertEqual(AppSettings.decode(Data("{}".utf8)).electricityPrice, 2_894)
        XCTAssertEqual(AppSettings(electricityPrice: -5).electricityPrice, 0)
        XCTAssertEqual(ProcessEnergy.watts(previous: 0, current: 6_000_000_000, elapsedNanos: 2_000_000_000), 3)
    }

    func testUSB() {
        let slow = USBDevice(id: 1, name: "T7", vendor: nil, mbps: USBSpeed.mbps(deviceSpeed: 2), isHub: false, isStorage: true)
        let mouse = USBDevice(id: 2, name: "Chuột", vendor: nil, mbps: 12, isHub: false, isStorage: false)
        let unknown = USBDevice(id: 3, name: "Ổ", vendor: nil, mbps: nil, isHub: false, isStorage: true)
        let ports = PortsSnapshot(usb: [slow, mouse, unknown])
        XCTAssertEqual(ports.slowStorage.map(\.id), [1])
        XCTAssertEqual(USBSpeed.describe(10_000), "10 Gb/s")
        XCTAssertEqual(USBSpeed.describe(480), "480 Mb/s (USB 2)")
        XCTAssertEqual(HardwareInsights.make(ssd: nil, ports: ports).count, 1)
    }

    func testThunderboltParser() throws {
        let json = """
        {"SPThunderboltDataType":[
          {"_name":"thunderboltusb4_bus_1","receptacle_1_tag":{"receptacle_id_key":"2","current_speed_key":"Up to 120 Gb/s","receptacle_status_key":"receptacle_no_devices_connected"}},
          {"_name":"thunderboltusb4_bus_0","receptacle_1_tag":{"receptacle_id_key":"1","current_speed_key":"40 Gb/s","receptacle_status_key":"receptacle_connected"},
           "_items":[{"_name":"Dock","device_name_key":"CalDigit TS4","_items":[{"_name":"Studio Display"}]}]}]}
        """
        let ports = try XCTUnwrap(ThunderboltParser.parse(Data(json.utf8)))
        XCTAssertEqual(ports.map(\.number), ["1", "2"])
        XCTAssertEqual(ports.map(\.isConnected), [true, false])
        XCTAssertEqual(ports[0].devices, ["CalDigit TS4", "Studio Display"])
        XCTAssertEqual(ports[1].speedText, "Tối đa 120 Gb/s")
        XCTAssertNil(ThunderboltParser.parse(Data("x".utf8)))
    }
}
