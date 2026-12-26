import XCTest
@testable import StudioCore

private var utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()

private func minute(_ t: TimeInterval, cpu: Double, memory: Double = 0.5, temp: Double? = 50,
                    power: Double? = 40) -> HistoryBucket {
    HistoryBucket(time: t, cpu: cpu, cpuSystem: cpu / 3, memory: memory, networkIn: 0, networkOut: 0,
                  diskRead: 0, diskWrite: 0, gpu: nil, temperature: temp, power: power)
}

final class InsightTests: XCTestCase {
    // "Bây giờ" = 2026-12-20 12:00 UTC.
    let now = Date(timeIntervalSince1970: 1_797_768_000)

    func testCollectingWhenTooLittleData() {
        let r = InsightEngine.insights([minute(0, cpu: 0.1)], now: now, calendar: utc)
        XCTAssertEqual(r.map(\.key), ["collecting"])
    }

    func testTrendHottestBusyMemoryNightEnergy() {
        let t = now.timeIntervalSince1970
        let midnight = utc.startOfDay(for: now).timeIntervalSince1970
        var buckets: [HistoryBucket] = []
        // 6 ngày trước: CPU 10%.
        for i in 0..<600 { buckets.append(minute(t - 5 * 86_400 + Double(i) * 60, cpu: 0.10)) }
        // Hôm nay 0–6 giờ: CPU 30% (bận đêm), 6–12 giờ: CPU 40%, có 90 phút trên 80%, một lúc 88°C.
        for m in 0..<(12 * 60) {
            let time = midnight + Double(m) * 60
            var cpu = m < 360 ? 0.30 : 0.40
            if m >= 600 && m < 690 { cpu = 0.9 }
            buckets.append(minute(time, cpu: cpu, memory: 0.9, temp: m == 615 ? 88 : 55, power: 60))
        }
        let r = InsightEngine.insights(buckets, now: now, calendar: utc)
        let byKey = Dictionary(uniqueKeysWithValues: r.map { ($0.key, $0) })
        XCTAssertEqual(byKey["cpu-trend"]?.tone, .warning)
        XCTAssertTrue(byKey["cpu-trend"]?.title.contains("cao hơn") ?? false)
        XCTAssertEqual(byKey["hottest"]?.title, "Nhiệt độ cao nhất 88°C")
        XCTAssertTrue(byKey["hottest"]?.detail.contains("10:15") ?? false)
        XCTAssertEqual(byKey["hottest"]?.tone, .warning)
        XCTAssertEqual(byKey["busy"]?.title, "CPU trên 80% trong 1 giờ 30 phút")
        XCTAssertEqual(byKey["memory"]?.tone, .warning)
        XCTAssertNotNil(byKey["night"])
        // 720 phút × 60 W = 12 kWh·phút → 0.72 kWh.
        XCTAssertTrue(byKey["energy"]?.title.contains("0,72 kWh") ?? false)
    }

    func testCalmDay() {
        let t = now.timeIntervalSince1970
        let buckets = (0..<200).map { minute(t - Double(200 - $0) * 60, cpu: 0.1, memory: 0.4, temp: 45, power: nil) }
        let r = InsightEngine.insights(buckets, now: now, calendar: utc)
        XCTAssertEqual(r.first { $0.key == "memory" }?.tone, .good)
        XCTAssertNil(r.first { $0.key == "busy" })
        XCTAssertNil(r.first { $0.key == "energy" })       // không có số liệu điện
        XCTAssertEqual(r.first { $0.key == "hottest" }?.tone, .good)
    }
}

final class CSVTests: XCTestCase {
    func testCSV() {
        let csv = HistoryCSV.make([minute(60, cpu: 0.5, temp: nil), minute(0, cpu: 0.25)], timeZone: TimeZone(identifier: "UTC")!)
        let lines = csv.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines[0], HistoryCSV.header)
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[1].hasPrefix("1970-01-01 00:00,25.0,8.3,,50.0,50.0,40.0,0,0,0,0"))
        XCTAssertTrue(lines[2].hasPrefix("1970-01-01 00:01,50.0,16.7,,50.0,,40.0"))
    }
}

final class DiskAlertAndStackedTests: XCTestCase {
    func testDiskAlertWithLongCooldown() {
        var e = AlertEvaluator(requiredConsecutive: 1, cooldown: 60)
        let t = AlertThresholds()
        let low = AlertInputs(cpuFraction: 0, memoryFraction: 0, temperature: nil, diskFreeFraction: 0.05)
        let t0 = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(e.evaluate(low, thresholds: t, now: t0), [.disk])
        XCTAssertEqual(e.evaluate(low, thresholds: t, now: t0.addingTimeInterval(3_600)), [])
        XCTAssertEqual(e.evaluate(low, thresholds: t, now: t0.addingTimeInterval(MonitorDefaults.diskAlertCooldown + 1)), [.disk])
        XCTAssertFalse(AlertEvaluator.isOver(.disk, AlertInputs(cpuFraction: 0, memoryFraction: 0, temperature: nil), t))
        let old = try? JSONDecoder().decode(AlertThresholds.self, from: Data(#"{"cpuPercent": 80}"#.utf8))
        XCTAssertEqual(old?.diskFreePercent, MonitorDefaults.diskFreeAlertPercent)
    }

    func testStackedMode() {
        let snap = MetricsSnapshot(
            timestamp: Date(), cpuTotal: 0.5, cores: [], memory: .zero, swapUsed: 0, memoryFreePercent: nil,
            gpu: nil, network: .zero, disk: .zero, diskSpace: nil,
            temperatures: TemperatureClassifier.summarize([TemperatureReading(name: "PMU tdie1", celsius: 60)]),
            processes: [])
        let c = MenuBarContentBuilder.content(for: .temperature, snapshot: snap, history: [], mode: .stacked)
        XCTAssertTrue(c.stacked)
        XCTAssertEqual(c.label, "Nhiệt")
        XCTAssertEqual(c.lines, ["60°"])
        XCTAssertEqual(c.visual, .none)
        let net = MenuBarContentBuilder.content(for: .network, snapshot: snap, history: [], mode: .stacked)
        XCTAssertFalse(net.stacked)                  // không hỗ trợ → đầy đủ
    }

    func testWidgetPayloadNewHistoriesDecodeFromOldFile() {
        let old = WidgetPayload.decode(Data(#"{"updated": 1, "cpuHistory": [0.1, null]}"#.utf8))
        XCTAssertEqual(old?.cpuHistory, [0.1, nil])
        XCTAssertEqual(old?.gpuHistory, [])
    }
}
