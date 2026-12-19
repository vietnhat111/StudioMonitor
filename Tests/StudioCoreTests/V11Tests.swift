import XCTest
@testable import StudioCore

final class SMCTests: XCTestCase {
    func testParamStructMatchesCLayout() {
        XCTAssertEqual(MemoryLayout<SMCParamStruct>.size, 80)
        XCTAssertEqual(MemoryLayout<SMCParamStruct>.offset(of: \SMCParamStruct.keyInfo), 28)
        XCTAssertEqual(MemoryLayout<SMCParamStruct>.offset(of: \SMCParamStruct.result), 40)
        XCTAssertEqual(MemoryLayout<SMCParamStruct>.offset(of: \SMCParamStruct.data8), 42)
        XCTAssertEqual(MemoryLayout<SMCParamStruct>.offset(of: \SMCParamStruct.data32), 44)
        XCTAssertEqual(MemoryLayout<SMCParamStruct>.offset(of: \SMCParamStruct.bytes), 48)
    }

    func testFourCC() {
        XCTAssertEqual(FourCC.code("FNum"), 0x464E_756D)
        XCTAssertEqual(FourCC.string(FourCC.code("F0Ac")), "F0Ac")
    }

    func testDecode() {
        let flt = FourCC.code("flt ")
        let bits = Float(1234.5).bitPattern
        let le = [UInt8(bits & 0xff), UInt8(bits >> 8 & 0xff), UInt8(bits >> 16 & 0xff), UInt8(bits >> 24)]
        XCTAssertEqual(SMCDecoder.decode(type: flt, bytes: le), 1234.5)
        XCTAssertEqual(SMCDecoder.decode(type: FourCC.code("fpe2"), bytes: [0x1F, 0x40]), 2000)
        XCTAssertEqual(SMCDecoder.decode(type: FourCC.code("sp78"), bytes: [0x32, 0x80]), 50.5)
        XCTAssertEqual(SMCDecoder.decode(type: FourCC.code("ui8 "), bytes: [2]), 2)
        XCTAssertEqual(SMCDecoder.decode(type: FourCC.code("ui32"), bytes: [0, 0, 1, 0]), 256)
        XCTAssertNil(SMCDecoder.decode(type: FourCC.code("ui16"), bytes: [1]))
        XCTAssertNil(SMCDecoder.decode(type: FourCC.code("xxxx"), bytes: [1, 2, 3, 4]))
    }

    func testFanFraction() {
        XCTAssertEqual(FanReading(id: 0, rpm: 1500, minRPM: 1000, maxRPM: 2000).fraction, 0.5)
        XCTAssertNil(FanReading(id: 0, rpm: 1500, minRPM: nil, maxRPM: 2000).fraction)
        XCTAssertEqual(FanReading(id: 0, rpm: 500, minRPM: 1000, maxRPM: 2000).fraction, 0)
    }
}

final class MenuBarTests: XCTestCase {
    func testParseKeepsCanonicalOrderAndDropsUnknown() {
        XCTAssertEqual(MenuBarItemKind.parse(["network", "cpu", "bogus", "cpu"]), [.cpu, .network])
    }

    func testSparklinePadsAndClamps() {
        XCTAssertEqual(Sparkline.tail([0.5, 2, -1], count: 5), [0, 0, 0.5, 1, 0])
        XCTAssertEqual(Sparkline.tail([0.1, 0.2, 0.3], count: 2), [0.2, 0.3])
        XCTAssertEqual(Sparkline.tail([1], count: 0), [])
    }

    func testContentBuilder() {
        let snap = MetricsSnapshot(
            timestamp: Date(), cpuTotal: 0.25, cores: [], memory: .zero, swapUsed: 0, memoryFreePercent: nil,
            gpu: nil, network: IORates(inPerSecond: 2_500_000, outPerSecond: 300), disk: .zero, diskSpace: nil,
            temperatures: .unavailable, processes: [], fans: [FanReading(id: 0, rpm: 1210, minRPM: nil, maxRPM: nil)],
            systemPower: 42.4)
        let cpu = MenuBarContentBuilder.content(for: .cpu, snapshot: snap, history: [HistoryPoint(snap)], showGraph: true)
        XCTAssertEqual(cpu.lines, ["25%"])
        guard case .bars(let bars) = cpu.visual else { return XCTFail("CPU phải có biểu đồ cột") }
        XCTAssertEqual(bars.count, Sparkline.barCount)
        XCTAssertEqual(bars.last, 0.25)
        let net = MenuBarContentBuilder.content(for: .network, snapshot: snap, history: [], showGraph: true)
        XCTAssertEqual(net.lines, ["↑ 0.3K", "↓ 2.5M"])
        XCTAssertEqual(net.visual, .none)
        XCTAssertEqual(MenuBarContentBuilder.content(for: .gpu, snapshot: snap, history: [], showGraph: false).lines,
                       [Format.placeholder])
        XCTAssertEqual(MenuBarContentBuilder.content(for: .fan, snapshot: snap, history: [], showGraph: false).lines,
                       ["1210 rpm"])
        XCTAssertEqual(MenuBarContentBuilder.content(for: .power, snapshot: snap, history: [], showGraph: false).lines,
                       ["42 W"])
        XCTAssertEqual(MenuBarContentBuilder.content(for: .cpu, snapshot: nil, history: [], showGraph: true).lines,
                       [Format.placeholder])
    }
}

final class SettingsMigrationTests: XCTestCase {
    func testV10SettingsWithTemperatureOffKeepChoice() {
        let json = #"{"sampleInterval": 3, "showTemperatureInMenuBar": false}"#
        let s = AppSettings.decode(json.data(using: .utf8))
        XCTAssertEqual(s.sampleInterval, 3)
        XCTAssertFalse(s.showsMenuBarItem(.temperature))
        XCTAssertTrue(s.showsMenuBarItem(.cpu))
        XCTAssertTrue(s.menuBarGraphs)
    }

    func testV10DefaultsGetDefaultItems() {
        let s = AppSettings.decode(#"{"alertsEnabled": true}"#.data(using: .utf8))
        XCTAssertEqual(s.menuBarKinds, MenuBarItemKind.defaultItems)
    }

    func testToggleItemsAndNeverEmpty() {
        var s = AppSettings(menuBarItems: ["cpu"])
        s.setMenuBarItem(.fan, visible: true)
        XCTAssertEqual(s.menuBarKinds, [.cpu, .fan])
        s.setMenuBarItem(.cpu, visible: false)
        s.setMenuBarItem(.fan, visible: false)
        XCTAssertEqual(s.menuBarItems, [])
        XCTAssertEqual(s.menuBarKinds, [.cpu])
        XCTAssertEqual(AppSettings.decode(s.encoded()), s)
    }
}

final class CompactFormatTests: XCTestCase {
    func testCompact() {
        XCTAssertEqual(Format.compactRate(0), "0K")
        XCTAssertEqual(Format.compactRate(340_000), "340K")
        XCTAssertEqual(Format.compactRate(1_200_000), "1.2M")
        XCTAssertEqual(Format.watts(42.4), "42 W")
        XCTAssertEqual(Format.watts(nil), Format.placeholder)
        XCTAssertEqual(Format.rpm(1210.4), "1210 rpm")
    }
}
