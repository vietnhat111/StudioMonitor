import XCTest
@testable import StudioCore

final class RingBufferTests: XCTestCase {
    func testKeepsOrderBeforeAndAfterWrap() {
        var b = RingBuffer<Int>(capacity: 3)
        XCTAssertNil(b.last)
        b.append(1); b.append(2)
        XCTAssertEqual(b.elements, [1, 2])
        XCTAssertEqual(b.last, 2)
        b.append(3); b.append(4); b.append(5)
        XCTAssertEqual(b.elements, [3, 4, 5])
        XCTAssertEqual(b.last, 5)
        XCTAssertEqual(b.count, 3)
    }
}

final class CPUTests: XCTestCase {
    func testFraction() {
        let a = CPUTicks(user: 10, system: 10, idle: 80, nice: 0)
        let b = CPUTicks(user: 40, system: 20, idle: 140, nice: 0)
        // busy +40, total +100
        XCTAssertEqual(CPUUsage.fraction(previous: a, current: b), 0.4, accuracy: 1e-9)
    }

    func testCounterResetGivesZero() {
        let a = CPUTicks(user: 100, system: 100, idle: 100, nice: 0)
        XCTAssertEqual(CPUUsage.fraction(previous: a, current: .zero), 0)
        XCTAssertEqual(CPUUsage.fraction(previous: a, current: a), 0)
    }

    func testCoreCountChangeGivesZeros() {
        XCTAssertEqual(CPUUsage.fractions(previous: [], current: [.zero, .zero]), [0, 0])
    }

    func testCoreLayout() {
        XCTAssertEqual(CoreLayout.kinds(total: 4, efficiency: 1, performance: 3),
                       [.efficiency, .performance, .performance, .performance])
        XCTAssertEqual(CoreLayout.kinds(total: 3, efficiency: 1, performance: 1),
                       [.unknown, .unknown, .unknown])
        XCTAssertEqual(CoreLayout.kinds(total: 0, efficiency: 0, performance: 0), [])
    }
}

final class RateTests: XCTestCase {
    func testPerSecond() {
        XCTAssertEqual(Rate.perSecond(previous: 0, current: 2000, elapsed: 2), 1000)
        XCTAssertEqual(Rate.perSecond(previous: 5000, current: 10, elapsed: 2), 0)
        XCTAssertEqual(Rate.perSecond(previous: 0, current: 10, elapsed: 0), 0)
    }

    func testPairFirstCallIsZero() {
        var r = CounterPairRate()
        let first = r.update(a: 100, b: 100, time: 0)
        XCTAssertEqual(first.a, 0); XCTAssertEqual(first.b, 0)
        let second = r.update(a: 1100, b: 600, time: 1)
        XCTAssertEqual(second.a, 1000); XCTAssertEqual(second.b, 500)
    }
}

final class MemoryTests: XCTestCase {
    func testActivityMonitorFormula() {
        let p = MemoryPages(internalPages: 100, purgeable: 20, external: 30, wired: 10, compressed: 5)
        let u = MemoryCalculator.usage(pages: p, pageSize: 10, totalBytes: 10_000)
        XCTAssertEqual(u.app, 800)
        XCTAssertEqual(u.used, 800 + 100 + 50)
        XCTAssertEqual(u.cached, 500)
        XCTAssertEqual(u.fraction, 0.095, accuracy: 1e-9)
    }

    func testClampsAndHandlesZeroTotal() {
        let p = MemoryPages(internalPages: 5, purgeable: 10, external: 0, wired: 1000, compressed: 0)
        let u = MemoryCalculator.usage(pages: p, pageSize: 1, totalBytes: 100)
        XCTAssertEqual(u.app, 0)
        XCTAssertEqual(u.used, 100)
        XCTAssertEqual(MemoryUsage.zero.fraction, 0)
    }
}

final class ProcessTests: XCTestCase {
    func testPercent() {
        XCTAssertEqual(ProcessCPU.percent(previousNanos: 0, currentNanos: 500, elapsedNanos: 1000), 50)
        XCTAssertEqual(ProcessCPU.percent(previousNanos: 0, currentNanos: 3000, elapsedNanos: 1000), 300)
        XCTAssertEqual(ProcessCPU.percent(previousNanos: 10, currentNanos: 5, elapsedNanos: 1000), 0)
    }

    func testRank() {
        let items = [
            ProcessUsage(pid: 1, name: "a", cpuPercent: 5, memoryBytes: 900),
            ProcessUsage(pid: 2, name: "b", cpuPercent: 50, memoryBytes: 10),
            ProcessUsage(pid: 3, name: "c", cpuPercent: 5, memoryBytes: 1000),
        ]
        XCTAssertEqual(TopProcesses.rank(items, by: .cpu, limit: 2).map(\.pid), [2, 3])
        XCTAssertEqual(TopProcesses.rank(items, by: .memory, limit: 3).map(\.pid), [3, 1, 2])
        XCTAssertEqual(TopProcesses.rank(items, by: .cpu, limit: 0), [])
    }
}

final class TemperatureTests: XCTestCase {
    func testSummarize() {
        let s = TemperatureClassifier.summarize([
            TemperatureReading(name: "PMU tdie1", celsius: 50),
            TemperatureReading(name: "PMU tdie2", celsius: 70),
            TemperatureReading(name: "NAND CH0 temp", celsius: 40),
            TemperatureReading(name: "broken", celsius: -1),
            TemperatureReading(name: "PMU tdie9", celsius: .nan),
        ])
        XCTAssertEqual(s.cpuAverage, 60)
        XCTAssertEqual(s.cpuMax, 70)
        XCTAssertEqual(s.hottest, 70)
        XCTAssertEqual(s.sensorCount, 3)
        XCTAssertEqual(s.primary, 70)
    }

    func testFallbackWhenNoCPUSensor() {
        let s = TemperatureClassifier.summarize([TemperatureReading(name: "NAND", celsius: 45)])
        XCTAssertNil(s.cpuMax)
        XCTAssertEqual(s.primary, 45)
        XCTAssertEqual(TemperatureClassifier.summarize([]), .unavailable)
    }
}

final class AlertTests: XCTestCase {
    let t = AlertThresholds(cpuPercent: 90, memoryPercent: 90, temperatureCelsius: 95)
    let hot = AlertInputs(cpuFraction: 0.95, memoryFraction: 0.1, temperature: nil)
    let calm = AlertInputs(cpuFraction: 0.1, memoryFraction: 0.1, temperature: 40)

    func testNeedsConsecutiveSamplesAndCooldown() {
        var e = AlertEvaluator(requiredConsecutive: 3, cooldown: 60)
        let t0 = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(e.evaluate(hot, thresholds: t, now: t0), [])
        XCTAssertEqual(e.evaluate(hot, thresholds: t, now: t0), [])
        XCTAssertEqual(e.evaluate(hot, thresholds: t, now: t0), [.cpu])
        XCTAssertEqual(e.evaluate(hot, thresholds: t, now: t0.addingTimeInterval(30)), [])
        XCTAssertEqual(e.evaluate(hot, thresholds: t, now: t0.addingTimeInterval(61)), [.cpu])
    }

    func testStreakResetsWhenCalm() {
        var e = AlertEvaluator(requiredConsecutive: 2, cooldown: 0)
        let now = Date()
        _ = e.evaluate(hot, thresholds: t, now: now)
        _ = e.evaluate(calm, thresholds: t, now: now)
        XCTAssertEqual(e.evaluate(hot, thresholds: t, now: now), [])
    }

    func testMissingTemperatureNeverAlerts() {
        XCTAssertFalse(AlertEvaluator.isOver(.temperature, hot, t))
    }

    func testLevels() {
        XCTAssertEqual(UsageLevel.forFraction(0.5), .normal)
        XCTAssertEqual(UsageLevel.forFraction(0.75), .warning)
        XCTAssertEqual(UsageLevel.forFraction(0.95), .critical)
        XCTAssertEqual(UsageLevel.forCelsius(nil), .normal)
        XCTAssertEqual(UsageLevel.forCelsius(99), .critical)
    }
}

final class SettingsTests: XCTestCase {
    func testDefaultsForMissingKeysAndIgnoresUnknown() {
        let json = #"{"alertsEnabled": false, "futureKey": 123, "thresholds": {"cpuPercent": 70}}"#
        let s = AppSettings.decode(json.data(using: .utf8))
        XCTAssertFalse(s.alertsEnabled)
        XCTAssertEqual(s.sampleInterval, MonitorDefaults.sampleInterval)
        XCTAssertEqual(s.thresholds.cpuPercent, 70)
        XCTAssertEqual(s.thresholds.memoryPercent, MonitorDefaults.memoryAlertPercent)
    }

    func testCorruptDataGivesDefaults() {
        XCTAssertEqual(AppSettings.decode(Data("not json".utf8)), AppSettings())
        XCTAssertEqual(AppSettings.decode(nil), AppSettings())
    }

    func testClampAndRoundTrip() {
        var s = AppSettings(sampleInterval: 999)
        XCTAssertEqual(s.sampleInterval, MonitorDefaults.maxSampleInterval)
        s.processSort = "weird"
        XCTAssertEqual(s.sort, .cpu)
        XCTAssertEqual(AppSettings.decode(s.encoded()), s)
    }
}

final class FormatTests: XCTestCase {
    func testFormats() {
        XCTAssertEqual(Format.bytes(UInt64(512)), "512 B")
        XCTAssertEqual(Format.bytes(1_500_000.0), "1.5 MB")
        XCTAssertEqual(Format.bytes(64_000_000_000.0), "64 GB")
        XCTAssertEqual(Format.rate(2_000), "2.0 KB/s")
        XCTAssertEqual(Format.percent(0.42), "42%")
        XCTAssertEqual(Format.percentValue(3.26), "3.3%")
        XCTAssertEqual(Format.percentValue(0), "0%")
        XCTAssertEqual(Format.celsius(61.6), "62°C")
        XCTAssertEqual(Format.celsius(nil), Format.placeholder)
        XCTAssertEqual(Format.bytes(-1.0), Format.placeholder)
    }
}
