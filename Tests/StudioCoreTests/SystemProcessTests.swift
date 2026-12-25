@testable import StudioCore
import XCTest

final class SystemProcessTests: XCTestCase {
    func testParsePS() {
        let text = """
          412 2163:29.07 1501232 /System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer
            1   0:12.50   20480 /sbin/launchd
          900   1:02:03.50  1024 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
        hỏng
        """
        let rows = SystemProcesses.parse(text)
        XCTAssertEqual(rows.map(\.name), ["WindowServer", "launchd", "Google Chrome"])
        XCTAssertEqual(rows[0].cpuSeconds, 2_163 * 60 + 29.07, accuracy: 0.001)
        XCTAssertEqual(rows[0].memoryBytes, 1_501_232 * 1_024)
        XCTAssertEqual(rows[2].cpuSeconds, 3_723.5, accuracy: 0.001)
        XCTAssertEqual(SystemProcesses.seconds("2-03:04:05"), 2 * 86_400 + 11_045)
        XCTAssertNil(SystemProcesses.seconds("ab"))
    }

    func testGPUPercentPerProcess() {
        typealias C = ProcessGPU.Client
        XCTAssertEqual(ProcessGPU.pid(creator: "pid 412, WindowServer"), 412)
        XCTAssertNil(ProcessGPU.pid(creator: "412")); XCTAssertNil(ProcessGPU.pid(creator: "pid 0, x"))
        let before: [UInt64: C] = [1: C(pid: 412, nanos: 100), 2: C(pid: 412, nanos: 0), 3: C(pid: 9, nanos: 500)]
        let after: [UInt64: C] = [1: C(pid: 412, nanos: 200), 2: C(pid: 412, nanos: 150), 3: C(pid: 9, nanos: 400), 4: C(pid: 7, nanos: 900)]
        XCTAssertEqual(ProcessGPU.percent(previous: before, current: after, elapsedNanos: 1_000), [412: 25],
                       "gộp nhiều kết nối; bỏ bộ đếm chạy lùi và kết nối mới")
        XCTAssertEqual(ProcessGPU.percent(previous: before, current: after, elapsedNanos: 0), [:])
    }
}
