@testable import StudioCore
import XCTest

final class V16Tests: XCTestCase {
    func testSplitUnit() {
        XCTAssertTrue(Format.splitUnit("42%") == ("42", "%"))
        XCTAssertTrue(Format.splitUnit("1,2 MB/s") == ("1,2", "MB/s"))
        XCTAssertTrue(Format.splitUnit("58°C") == ("58", "°C"))
        XCTAssertTrue(Format.splitUnit("1200") == ("1200", ""))
        XCTAssertTrue(Format.splitUnit("—") == ("—", ""))
        XCTAssertTrue(Format.splitUnit("") == ("", ""))
    }
}
