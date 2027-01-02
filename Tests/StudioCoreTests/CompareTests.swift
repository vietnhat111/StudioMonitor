@testable import StudioCore
import XCTest

/// Các chỗ lệch tìm được khi đặt cạnh Stats trên Mac Studio M5 Max.
final class CompareTests: XCTestCase {
    func testMemoryUsesBinaryUnits() {
        XCTAssertEqual(Format.memory(38_654_705_664), "36 GB", "máy bán ra ghi 36 GB")
        XCTAssertEqual(Format.bytes(512_000_000_000.0), "512 GB")
        XCTAssertEqual(Format.memory(0), "0 B")
    }

    func testMenuBarTextSizeFitsAndDecodes() {
        let capRatio = 0.71   // chiều cao chữ hoa của SF so với cỡ chữ
        for size in MenuBarTextSize.allCases {
            XCTAssertLessThanOrEqual((size.label + size.value) * capRatio + size.rowGap, MenuBarTextSize.imageHeight - 2, "\(size) phải chừa ít nhất 1 điểm trên dưới")
            XCTAssertLessThanOrEqual(size.pair * 2 * capRatio + size.rowGap, MenuBarTextSize.imageHeight - 2)
        }
        XCTAssertEqual(AppSettings.decode(Data("{}".utf8)).textSize, .medium)
        XCTAssertEqual(AppSettings.decode(Data(#"{"menuBarTextSize":"lạ"}"#.utf8)).textSize, .medium)
        var s = AppSettings(); s.textSize = .large
        XCTAssertEqual(AppSettings.decode(s.encoded()).textSize, .large)
    }

    func testSelfUsage() {
        XCTAssertEqual(SelfUsage.fraction(cpuBefore: 1, cpuNow: 1.5, wallBefore: 10, wallNow: 12), 0.25)
        XCTAssertNil(SelfUsage.fraction(cpuBefore: 1, cpuNow: 1.5, wallBefore: 10, wallNow: 10))
        XCTAssertNil(SelfUsage.fraction(cpuBefore: 2, cpuNow: 1, wallBefore: 10, wallNow: 12))
        let calm = SelfUsage.report(fractions: [0.01, 0.03], menuBarRedraws: 30, seconds: 60)
        XCTAssertEqual(calm, ["[Chính app] CPU trung bình 2.0% một lõi, cao nhất 3.0%, trong 2 lần đo; vẽ lại thanh menu 0.5 lần mỗi giây"])
        XCTAssertTrue(SelfUsage.report(fractions: [0.9, 0.94], menuBarRedraws: 60_000, seconds: 60)[0].hasSuffix("CAO BẤT THƯỜNG"))
        XCTAssertEqual(SelfUsage.report(fractions: [], menuBarRedraws: 0, seconds: 0).count, 1)
        let counter = EventCounter(); counter.add(); counter.add()
        XCTAssertEqual(counter.value, 2)
    }

    func testWelcomeFlagAndSelfWarning() {
        XCTAssertFalse(AppSettings().welcomeDone)
        XCTAssertFalse(AppSettings.decode(Data("{}".utf8)).welcomeDone)
        var s = AppSettings(); s.welcomeDone = true
        XCTAssertTrue(AppSettings.decode(s.encoded()).welcomeDone)
        XCTAssertTrue(SelfUsage.warning(0.92).hasPrefix("Studio Monitor vừa dùng trung bình 92% một lõi CPU"))
    }

    func testTickProfileAndSelfWatch() {
        var p = TickProfile()
        XCTAssertEqual(p.report(), ["[Chi phí mỗi lần đo] chưa có số liệu"])
        p.add("smc", 0.004); p.add("nhiệt độ", 0.030); p.endTick()
        p.add("smc", 0.006); p.endTick()
        XCTAssertEqual(p.report(), ["[Chi phí mỗi lần đo] tổng 20.0 ms, trung bình trên 2 lần: nhiệt độ 15.00, smc 5.00"])

        let calm = Array(repeating: 0.05, count: 20), hot = Array(repeating: 0.9, count: 10)
        XCTAssertFalse(SelfWatch.shouldCapture(recent: calm, now: 100, lastCapture: nil))
        XCTAssertFalse(SelfWatch.shouldCapture(recent: Array(hot.prefix(5)), now: 100, lastCapture: nil), "chưa đủ lâu")
        XCTAssertTrue(SelfWatch.shouldCapture(recent: calm + hot, now: 100, lastCapture: nil))
        XCTAssertFalse(SelfWatch.shouldCapture(recent: calm + hot, now: 100, lastCapture: 50), "vừa chụp xong")
        XCTAssertTrue(SelfWatch.shouldCapture(recent: calm + hot, now: 5_000, lastCapture: 50))

        let sample = """
        Call graph:
            2500 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)
            + 2400 StatusItemController.redraw()  (in StudioMonitor) + 120
            +   12 small()  (in AppKit)
            8 Thread_2
        Total number in stack (recursive counted multiple, when >=5):

        Sort by top of stack, same collapsed (when >= 5):
                redraw()  (in StudioMonitor)        2400
        Binary Images:
               0x1000 - 0x2000 +StudioMonitor /Users/ai-do/Applications/StudioMonitor.app
        """
        let d = SelfWatch.digest(sample)
        XCTAssertTrue(d[0].hasPrefix("Sort by top of stack")); XCTAssertTrue(d[1].contains("redraw()"))
        XCTAssertEqual(d.filter { $0.contains("2400 StatusItemController.redraw()") }.count, 1)
        XCTAssertFalse(d.contains { $0.contains("small()") || $0.contains("/Users/") })
    }

    func testGPUComparison() {
        let c = GPUComparison.make([.init(measured: 0.10, driver: 0.20), .init(measured: 0.10, driver: 0), .init(measured: 0.01, driver: 0)])
        XCTAssertEqual(c?.count, 3)
        XCTAssertEqual(c?.measuredMean ?? 0, 0.07, accuracy: 1e-9); XCTAssertEqual(c?.driverMean ?? 0, 0.2 / 3, accuracy: 1e-9)
        XCTAssertEqual(c?.meanGap ?? 0, 0.07, accuracy: 1e-9)
        XCTAssertEqual(c?.driverDropouts, 1, "GPU nghỉ thật thì không tính là mất số")
        XCTAssertNil(GPUComparison.make([])); XCTAssertEqual(GPUComparison.report([]).count, 1)
    }

    func testGPUActiveFraction() {
        let states: [(name: String, residency: Int64)] = [("OFF", 750), ("P1", 200), ("P2", 50)]
        XCTAssertEqual(FrequencyTable.activeFraction(states) ?? -1, 0.25, accuracy: 0.0001)
        XCTAssertNil(FrequencyTable.activeFraction([("OFF", 0), ("P1", 0)]))
        let raw = GPUUsage(device: 0, renderer: 0.1, memoryBytes: 5)
        XCTAssertEqual(raw.measured(0.25).device, 0.25); XCTAssertEqual(raw.measured(0.25).driver, raw.device); XCTAssertEqual(raw.measured(nil), raw)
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
