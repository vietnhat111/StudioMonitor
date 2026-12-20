import XCTest
@testable import StudioCore

final class BetaChannelTests: XCTestCase {
    private func release(_ tag: String, prerelease: Bool, draft: Bool = false) -> ReleaseInfo {
        let json = """
        {"tag_name":"\(tag)","prerelease":\(prerelease),"draft":\(draft),
         "assets":[{"name":"a.zip","browser_download_url":"https://x/a.zip","size":1}]}
        """
        return try! JSONDecoder().decode(ReleaseInfo.self, from: Data(json.utf8))
    }

    func testSelectorRespectsChannel() {
        let current = AppVersion(major: 1, minor: 5, patch: 0, build: 13)
        let list = [release("v1.5.0-b13", prerelease: false), release("v1.5.0-b15", prerelease: true),
                    release("v1.5.0-b14", prerelease: true), release("v1.6.0-b20", prerelease: true, draft: true)]
        XCTAssertNil(ReleaseSelector.best(list, over: current, allowPrerelease: false))
        XCTAssertEqual(ReleaseSelector.best(list, over: current, allowPrerelease: true)?.tag, "v1.5.0-b15")
        let withOfficial = list + [release("v1.6.0-b21", prerelease: false)]
        XCTAssertEqual(ReleaseSelector.best(withOfficial, over: current, allowPrerelease: false)?.tag, "v1.6.0-b21")
        XCTAssertEqual(ReleaseSelector.best(withOfficial, over: current, allowPrerelease: true)?.tag, "v1.6.0-b21")
    }

    func testUnreleasedSection() {
        let changelog = """
        # Changelog

        ## Chưa phát hành
        - Bản thử A

        ## 1.5.0
        - Cũ
        """
        XCTAssertEqual(ReleaseNotes.section(of: ReleaseNotes.unreleasedHeading, in: changelog), "- Bản thử A")
        XCTAssertEqual(ReleaseNotes.section(of: "1.5.0", in: changelog), "- Cũ")
    }

    func testSettingDefaultsOff() {
        XCTAssertFalse(AppSettings.decode(Data("{}".utf8)).receiveBetaUpdates)
        XCTAssertTrue(AppSettings.decode(Data(#"{"receiveBetaUpdates": true}"#.utf8)).receiveBetaUpdates)
    }
}
