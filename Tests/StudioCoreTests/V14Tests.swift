import XCTest
@testable import StudioCore

final class WidgetPayloadTests: XCTestCase {
    private func snapshot() -> MetricsSnapshot {
        var s = MetricsSnapshot(
            timestamp: Date(timeIntervalSince1970: 1_000), cpuTotal: 0.3, cores: [],
            memory: MemoryUsage(total: 100, used: 40, app: 0, wired: 0, compressed: 0, cached: 0),
            swapUsed: 0, memoryFreePercent: nil, gpu: GPUUsage(device: 0.2, renderer: nil, memoryBytes: nil),
            network: IORates(inPerSecond: 10, outPerSecond: 5), disk: .zero, diskSpace: nil,
            temperatures: TemperatureClassifier.summarize([TemperatureReading(name: "PMU tdie1", celsius: 55)]),
            processes: [], systemPower: 30)
        s.bluetooth = [
            BluetoothDevice(name: "Keyboard", kind: .keyboard, levels: [BatteryLevel(label: nil, percent: 70)]),
            BluetoothDevice(name: "Mouse", kind: .mouse, levels: [BatteryLevel(label: nil, percent: 12)]),
        ]
        return s
    }

    func testMakeTakesLastHourAndSortsBatteries() {
        let slots: [HistoryBucket?] = (0..<80).map { i in
            i % 10 == 0 ? nil : HistoryBucket(time: Double(i), cpu: Double(i) / 100, cpuSystem: 0, memory: 0.5,
                                               networkIn: 0, networkOut: 0, diskRead: 0, diskWrite: 0,
                                               gpu: nil, temperature: 50, power: nil)
        }
        let p = WidgetPayload.make(snapshot: snapshot(), lastHour: slots, info: .unknown)
        XCTAssertEqual(p.cpuHistory.count, WidgetPayload.historySlots)
        XCTAssertNil(p.cpuHistory[0])                 // ô 20 → nil
        XCTAssertEqual(p.cpuHistory.last ?? nil, 0.79)
        XCTAssertEqual(p.batteries.map(\.name), ["Mouse", "Keyboard"])
        XCTAssertEqual(p.lowestBattery?.percent, 12)
        XCTAssertEqual(p.lowestBattery?.deviceKind, .mouse)
        XCTAssertEqual(p.temperature, 55)
        XCTAssertEqual(p.memory, 0.4, accuracy: 1e-9)
    }

    func testRoundTripStaleAndTolerantDecode() {
        let p = WidgetPayload.make(snapshot: snapshot(), lastHour: [], info: .unknown)
        XCTAssertEqual(WidgetPayload.decode(p.encoded()), p)
        XCTAssertFalse(p.isStale(now: Date(timeIntervalSince1970: 1_000 + 60)))
        XCTAssertTrue(p.isStale(now: Date(timeIntervalSince1970: 1_000 + WidgetPayload.staleAfter + 1)))
        let minimal = WidgetPayload.decode(Data(#"{"updated": 5, "cpu": 0.5, "unknown": true}"#.utf8))
        XCTAssertEqual(minimal?.cpu, 0.5)
        XCTAssertEqual(minimal?.batteries, [])
        XCTAssertNil(WidgetPayload.decode(Data(#"{"cpu": 0.5}"#.utf8)))
        XCTAssertNil(WidgetPayload.decode(nil))
    }
}
