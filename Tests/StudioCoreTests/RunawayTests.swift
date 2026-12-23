@testable import StudioCore
import XCTest

final class RunawayTests: XCTestCase {
    private let limit: TimeInterval = 600

    private func app(_ name: String, _ cores: Double) -> ProcessUsage {
        ProcessUsage(pid: 1, name: name, cpuPercent: cores * 100, memoryBytes: 0, appPath: "/Applications/\(name).app")
    }

    /// Chạy từ `from` tới `to`, mỗi 10 giây một lần quét; gộp mọi kết quả lại.
    private func run(_ d: inout RunawayDetector, _ from: Double, _ to: Double, _ p: [ProcessUsage], front: String? = nil,
                     ignored: Set<String> = []) -> RunawayDetector.Update {
        var all = RunawayDetector.Update()
        for t in stride(from: from, through: to, by: 10) {
            let u = d.add(p, seconds: 10, at: t, frontmost: front, ignored: ignored, limit: limit)
            all.toNotify += u.toNotify; all.finished += u.finished
        }
        return all
    }

    func testNotifiesOnceThenRecordsWhenDone() {
        var d = RunawayDetector()
        XCTAssertTrue(run(&d, 10, 590, [app("Chrome", 1.5)]).toNotify.isEmpty)
        let hit = run(&d, 600, 1_200, [app("Chrome", 1.5)])
        XCTAssertEqual(hit.toNotify.map(\.name), ["Chrome"], "chỉ báo một lần")
        XCTAssertEqual(hit.toNotify[0].cores, 1.5, accuracy: 0.001)
        XCTAssertEqual(d.active.count, 1)
        let done = run(&d, 1_210, 1_400, [app("Chrome", 0.1)])
        XCTAssertEqual(done.finished.count, 1); XCTAssertEqual(done.finished[0].end, 1_200)
        XCTAssertEqual(done.finished[0].cores, 1.5, accuracy: 0.001, "lúc đã nghỉ không kéo trung bình xuống")
        XCTAssertTrue(d.active.isEmpty)
        XCTAssertTrue(run(&d, 1_410, 2_400, [app("Chrome", 1.5)]).toNotify.isEmpty, "chưa tới 3 giờ thì không nhắc lại")
        XCTAssertEqual(d.active.count, 1, "nhưng vẫn hiện trong app")
    }

    func testFrontmostLightAndIgnoredAppsAreQuiet() {
        var d = RunawayDetector()
        let r = run(&d, 10, 2_000, [app("Xcode", 5), app("Mail", 0.3), app("HandBrake", 8)], front: "Xcode", ignored: ["HandBrake"])
        XCTAssertEqual(r, RunawayDetector.Update()); XCTAssertTrue(d.active.isEmpty)
    }

    func testOpeningTheAppRestartsTheClock() {
        var d = RunawayDetector()
        _ = run(&d, 10, 500, [app("A", 2)])
        _ = run(&d, 510, 520, [app("A", 2)], front: "A")
        XCTAssertTrue(run(&d, 530, 1_100, [app("A", 2)]).toNotify.isEmpty)
        XCTAssertEqual(run(&d, 1_110, 1_200, [app("A", 2)]).toNotify.count, 1)
    }

    func testShortDipIsToleratedSleepIsNot() {
        var d = RunawayDetector()
        _ = run(&d, 10, 300, [app("A", 2)]); _ = run(&d, 310, 370, [app("A", 0)])
        XCTAssertEqual(run(&d, 380, 700, [app("A", 2)]).toNotify.count, 1)
        let afterSleep = d.add([app("A", 2)], seconds: 10, at: 9_000, frontmost: nil, ignored: [], limit: limit)
        XCTAssertEqual(afterSleep.finished.count, 1); XCTAssertTrue(d.active.isEmpty)
    }

    func testChildProcessesAddUp() {
        var d = RunawayDetector()
        XCTAssertEqual(run(&d, 10, 700, [app("Chrome", 0.5), app("Chrome", 0.5)]).toNotify.first?.cores ?? 0, 1, accuracy: 0.001)
    }

    func testCanQuitOnlyUserApps() {
        func make(_ p: String?) -> Bool { RunawayApp(time: 0, end: 1, name: "x", path: p, cores: 1).canQuit }
        XCTAssertTrue(make("/Applications/Zalo.app"))
        XCTAssertFalse(make("/System/Library/CoreServices/Finder.app")); XCTAssertFalse(make(nil))
    }

    func testSettingsTolerant() {
        let old = AppSettings.decode(Data("{}".utf8))
        XCTAssertTrue(old.runawayAlerts); XCTAssertEqual(old.runawayMinutes, 30); XCTAssertEqual(old.runawayIgnored, [])
        XCTAssertEqual(AppSettings.decode(Data(#"{"runawayMinutes":7}"#.utf8)).runawayMinutes, 30, "giá trị lạ → mặc định")
        var s = AppSettings(); s.runawayIgnored = ["HandBrake"]; s.runawayMinutes = 60
        XCTAssertEqual(AppSettings.decode(s.encoded()), s)
    }
}
