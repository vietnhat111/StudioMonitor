import XCTest
@testable import StudioCore

private func bucket(_ t: TimeInterval, cpu: Double, gpu: Double? = nil) -> HistoryBucket {
    HistoryBucket(time: t, cpu: cpu, cpuSystem: 0, memory: 0.5, networkIn: 0, networkOut: 0,
                  diskRead: 0, diskWrite: 0, gpu: gpu, temperature: nil, power: nil)
}

final class HistoryTests: XCTestCase {
    func testAggregatorEmitsAveragePerMinute() {
        var a = BucketAggregator(width: 60)
        XCTAssertNil(a.add(bucket(0, cpu: 0.2)))
        XCTAssertNil(a.add(bucket(30, cpu: 0.4, gpu: 0.5)))
        let done = a.add(bucket(61, cpu: 0.9))
        XCTAssertEqual(done?.time, 0)
        XCTAssertEqual(done?.cpu ?? 0, 0.3, accuracy: 1e-9)
        XCTAssertEqual(done?.gpu, 0.5)          // chỉ trung bình giá trị có mặt
        XCTAssertEqual(a.partial?.time, 60)
        XCTAssertEqual(a.partial?.cpu, 0.9)
    }

    func testDownsampleLeavesGapsAsNil() {
        let now: TimeInterval = 3_600
        let buckets = [bucket(0, cpu: 0.1), bucket(60, cpu: 0.3), bucket(1_800, cpu: 0.8)]
        let slots = HistoryDownsampler.slots(buckets, range: .hour, now: now)
        XCTAssertEqual(slots.count, 60)
        XCTAssertEqual(slots[0]?.cpu, 0.1)
        XCTAssertEqual(slots[1]?.cpu, 0.3)
        XCTAssertNil(slots[2])
        XCTAssertEqual(slots[30]?.cpu, 0.8)
        XCTAssertEqual(HistoryDownsampler.peak(slots) { $0.cpu }, 0.8)
        XCTAssertEqual(HistoryDownsampler.average(slots) { $0.cpu } ?? 0, 0.4, accuracy: 1e-9)
    }

    func testSlotTimes() {
        let times = HistoryDownsampler.slotTimes(range: .hour, now: 3_600)
        XCTAssertEqual(times.count, 60)
        XCTAssertEqual(times.first?.timeIntervalSince1970, 30)
        XCTAssertEqual(times.last?.timeIntervalSince1970, 3_570)
    }

    func testDownsampleAveragesWithinSlot() {
        let slots = HistoryDownsampler.slots([bucket(0, cpu: 0.2), bucket(60, cpu: 0.4)], range: .week, now: 604_800)
        XCTAssertEqual(slots.count, 336)
        XCTAssertEqual(slots[0]?.cpu ?? 0, 0.3, accuracy: 1e-9)
    }

    func testPruneAndTolerantDecode() {
        let kept = HistoryDownsampler.pruned([bucket(0, cpu: 0), bucket(700_000, cpu: 0)], now: 700_000)
        XCTAssertEqual(kept.map(\.time), [700_000])
        let decoded = try? JSONDecoder().decode(HistoryBucket.self, from: Data(#"{"t": 5, "c": 0.5}"#.utf8))
        XCTAssertEqual(decoded?.cpu, 0.5)
        XCTAssertEqual(decoded?.memory, 0)
        XCTAssertNil(try? JSONDecoder().decode(HistoryBucket.self, from: Data(#"{"c": 0.5}"#.utf8)))
        let round = try? JSONDecoder().decode(HistoryBucket.self, from: JSONEncoder().encode(bucket(9, cpu: 0.7, gpu: 0.1)))
        XCTAssertEqual(round, bucket(9, cpu: 0.7, gpu: 0.1))
    }
}

final class MenuBarOrderTests: XCTestCase {
    func testOrderAndMove() {
        var s = AppSettings(menuBarItems: ["cpu", "memory", "network"])
        XCTAssertEqual(s.menuBarOrderForEditing.prefix(3), [.cpu, .memory, .network])
        s.moveMenuBarItems(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(s.menuBarKinds, [.network, .cpu, .memory])
        s.moveMenuBarItems(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        XCTAssertEqual(s.menuBarKinds, [.cpu, .memory, .network])
        s.setMenuBarItem(.battery, visible: true)
        XCTAssertEqual(s.menuBarKinds.last, .battery)
        s.setMenuBarItem(.cpu, visible: false)
        XCTAssertEqual(s.menuBarKinds, [.memory, .network, .battery])
    }

    func testModesAndMigration() {
        var s = AppSettings()
        XCTAssertEqual(s.mode(for: .cpu), .stacked)
        s.setMode(.graph, for: .cpu)
        XCTAssertEqual(s.mode(for: .cpu), .graph)
        s.setMode(.graph, for: .network)            // không hỗ trợ → về mặc định
        XCTAssertEqual(s.mode(for: .network), .full)
        var all = AppSettings(); all.setMode(.graph, for: .cpu); all.setModeForAll(.stacked)
        XCTAssertEqual(all.mode(for: .cpu), .stacked); XCTAssertEqual(all.mode(for: .disk), .full, "ổ đĩa vốn đã hai dòng")
        let old = AppSettings.decode(Data(#"{"menuBarGraphs": false}"#.utf8))
        XCTAssertEqual(old.mode(for: .cpu), .value)
        XCTAssertEqual(AppSettings.decode(s.encoded()), s)
        XCTAssertEqual(AppSettings.decode(Data(#"{"lowBatteryPercent": 99}"#.utf8)).lowBatteryPercent, 50)
        XCTAssertEqual(AppSettings.decode(Data(#"{"historyRange": "zz"}"#.utf8)).range, .tenMinutes)
    }

    func testDisplayModesApply() {
        let snap = MetricsSnapshot(
            timestamp: Date(), cpuTotal: 0.5, cores: [], memory: .zero, swapUsed: 0, memoryFreePercent: nil,
            gpu: nil, network: .zero, disk: .zero, diskSpace: nil, temperatures: .unavailable, processes: [])
        let graph = MenuBarContentBuilder.content(for: .cpu, snapshot: snap, history: [], mode: .graph)
        XCTAssertEqual(graph.lines, [])
        XCTAssertNil(graph.label)
        let gv = MenuBarContentBuilder.content(for: .cpu, snapshot: snap, history: [], mode: .graphValue)
        XCTAssertNil(gv.label)
        XCTAssertEqual(gv.lines, ["50%"])
        let net = MenuBarContentBuilder.content(for: .network, snapshot: snap, history: [], mode: .graph)
        XCTAssertEqual(net.lines.count, 2)          // không có hình → vẫn hiện số
    }

    func testBatteryContent() {
        var snap = MetricsSnapshot(
            timestamp: Date(), cpuTotal: 0, cores: [], memory: .zero, swapUsed: 0, memoryFreePercent: nil,
            gpu: nil, network: .zero, disk: .zero, diskSpace: nil, temperatures: .unavailable, processes: [])
        snap.bluetooth = [BluetoothDevice(name: "Magic Mouse", kind: .mouse, levels: [BatteryLevel(label: nil, percent: 15)])]
        let c = MenuBarContentBuilder.content(for: .battery, snapshot: snap, history: [], mode: .full, batteryThreshold: 20)
        XCTAssertEqual(c.lines, ["15%"])
        XCTAssertEqual(c.level, .critical)
        XCTAssertEqual(c.visual, .symbol("battery.25percent"))
        XCTAssertEqual(MenuBarContentBuilder.batteryLevel(35, threshold: 20), .warning)
        XCTAssertEqual(MenuBarContentBuilder.batteryLevel(nil, threshold: 20), .normal)
    }
}

final class BluetoothTests: XCTestCase {
    let json = """
    {"SPBluetoothDataType":[{"controller_properties":{},
      "device_connected":[
        {"AirPods Pro của Nhật":{"device_batteryLevelLeft":"80%","device_batteryLevelRight":"79%",
          "device_batteryLevelCase":"45%","device_minorType":"Headphones"}},
        {"Magic Keyboard":{"device_batteryLevelMain":"62%","device_minorType":"Keyboard"}},
        {"Loa không pin":{"device_minorType":"Speaker"}}
      ],
      "device_not_connected":[{"Old Mouse":{"device_batteryLevelMain":"5%"}}]}]}
    """

    func testParseSystemProfiler() {
        let devices = BluetoothParser.parseSystemProfiler(Data(json.utf8))
        XCTAssertEqual(devices.map(\.name), ["AirPods Pro của Nhật", "Magic Keyboard"])
        XCTAssertEqual(devices[0].kind, .headphones)
        XCTAssertEqual(devices[0].levels.map(\.label), ["Trái", "Phải", "Hộp sạc"])
        XCTAssertEqual(devices[0].lowest, 45)
        XCTAssertEqual(devices[1].kind, .keyboard)
        XCTAssertEqual(BluetoothParser.parseSystemProfiler(Data("rác".utf8)), [])
    }

    func testPercentAndMerge() {
        XCTAssertEqual(BluetoothParser.percent("80%"), 80)
        XCTAssertEqual(BluetoothParser.percent(NSNumber(value: 7)), 7)
        XCTAssertNil(BluetoothParser.percent("120%"))
        let a = BluetoothDevice(name: "Mouse", kind: .mouse, levels: [BatteryLevel(label: nil, percent: 50)])
        let b = BluetoothDevice(name: "Mouse", kind: .mouse, levels: [BatteryLevel(label: nil, percent: 40)])
        let k = BluetoothDevice(name: "Kbd", kind: .keyboard, levels: [BatteryLevel(label: nil, percent: 90)])
        let merged = BluetoothParser.merge(primary: [a], secondary: [b, k])
        XCTAssertEqual(merged.map(\.name), ["Mouse", "Kbd"])     // thấp nhất trước
        XCTAssertEqual(merged[0].lowest, 50)                      // ưu tiên nguồn chính
        XCTAssertEqual(BluetoothDeviceKind.guess(minorType: nil, name: "Magic Trackpad"), .trackpad)
    }

    func testLowBatteryWatcherNotifiesOnceWithHysteresis() {
        var w = LowBatteryWatcher()
        func dev(_ p: Int) -> [BluetoothDevice] {
            [BluetoothDevice(name: "Mouse", kind: .mouse, levels: [BatteryLevel(label: nil, percent: p)])]
        }
        XCTAssertEqual(w.evaluate(dev(30), threshold: 20).count, 0)
        XCTAssertEqual(w.evaluate(dev(19), threshold: 20).count, 1)
        XCTAssertEqual(w.evaluate(dev(18), threshold: 20).count, 0)
        XCTAssertEqual(w.evaluate(dev(23), threshold: 20).count, 0)   // chưa qua độ trễ
        XCTAssertEqual(w.evaluate(dev(19), threshold: 20).count, 0)
        XCTAssertEqual(w.evaluate(dev(26), threshold: 20).count, 0)   // đã sạc → reset
        XCTAssertEqual(w.evaluate(dev(20), threshold: 20).count, 1)
        let caseOnly = [BluetoothDevice(name: "AirPods", kind: .headphones,
                                        levels: [BatteryLevel(label: "Hộp sạc", percent: 3)])]
        XCTAssertEqual(w.evaluate(caseOnly, threshold: 20).count, 0)
    }
}

final class UpdateTests: XCTestCase {
    func testVersionParsingAndOrdering() {
        XCTAssertEqual(AppVersion.parseTag("v1.3.0-b7"), AppVersion(major: 1, minor: 3, patch: 0, build: 7))
        XCTAssertEqual(AppVersion.parse("1.2", build: "6"), AppVersion(major: 1, minor: 2, patch: 0, build: 6))
        XCTAssertNil(AppVersion.parse("dev"))
        XCTAssertNil(AppVersion.parseTag("v1"))
        XCTAssertTrue(AppVersion.parse("1.10.0")! > AppVersion.parse("1.9.9")!)
        XCTAssertTrue(AppVersion.parse("1.3.0", build: "8")! > AppVersion.parse("1.3.0", build: "7")!)
        XCTAssertEqual(AppVersion.parseTag("v1.3.0-b7")?.description, "1.3.0 (build 7)")
    }

    func testReleaseDecisionAndDecode() throws {
        let json = """
        {"tag_name":"v1.3.0-b9","name":"Studio Monitor 1.3.0","body":"## Mới\\n- A","html_url":"https://github.com/x",
         "draft":false,"prerelease":false,"extra":1,
         "assets":[{"name":"StudioMonitor-1.3.0-b9.dmg","browser_download_url":"https://x/a.dmg","size":10},
                   {"name":"StudioMonitor-1.3.0-b9.zip","browser_download_url":"https://x/a.zip","size":5}]}
        """
        let r = try JSONDecoder().decode(ReleaseInfo.self, from: Data(json.utf8))
        XCTAssertEqual(r.zipAsset?.name, "StudioMonitor-1.3.0-b9.zip")
        XCTAssertTrue(r.isUpdate(over: AppVersion(major: 1, minor: 2, patch: 0, build: 6)))
        XCTAssertFalse(r.isUpdate(over: AppVersion(major: 1, minor: 3, patch: 0, build: 9)))
        let noZip = try JSONDecoder().decode(ReleaseInfo.self, from: Data(#"{"tag_name":"v9.0.0-b1"}"#.utf8))
        XCTAssertFalse(noZip.isUpdate(over: AppVersion(major: 1, minor: 0, patch: 0)))
    }

    func testReleaseNotes() {
        let changelog = """
        # Changelog

        ## 1.3.0
        ### Mới
        - Lịch sử
          - theo tuần
        Đoạn văn.

        ## 1.2.0
        - Cũ
        """
        let sec = ReleaseNotes.section(of: "1.3.0", in: changelog)
        XCTAssertFalse(sec.contains("Cũ"))
        XCTAssertEqual(ReleaseNotes.parse(sec), [
            .heading("Mới"), .bullet("Lịch sử", level: 0), .bullet("theo tuần", level: 1), .text("Đoạn văn."),
        ])
        XCTAssertEqual(ReleaseNotes.section(of: "9.9.9", in: changelog), "")
    }
}
