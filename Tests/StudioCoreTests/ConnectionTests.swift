@testable import StudioCore
import XCTest

final class ConnectionTests: XCTestCase {
    /// Chạy chuỗi (giây, độ trễ) qua bộ nhận biết, trả về các lần mất mạng đã kết thúc.
    private func run(_ d: inout OutageDetector, _ items: [(TimeInterval, Double?)], linkUp: Bool = true) -> [NetworkOutage] {
        items.compactMap { d.add(NetworkProbe(time: $0.0, latency: $0.1, linkUp: linkUp)) }
    }

    func testOutageNeedsTwoFailures() {
        var d = OutageDetector()
        XCTAssertTrue(run(&d, [(0, 9), (10, nil), (13, 9)]).isEmpty, "hỏng một lần thì bỏ qua")
        XCTAssertTrue(run(&d, [(20, nil), (23, nil)]).isEmpty)
        XCTAssertEqual(d.ongoing, NetworkOutage(time: 20, end: 23, cause: .internet))
        XCTAssertEqual(d.offlineFraction(at: 25), 1)
        XCTAssertEqual(run(&d, [(26, nil), (50, 8)]), [NetworkOutage(time: 20, end: 50, cause: .internet)])
        XCTAssertNil(d.ongoing); XCTAssertEqual(d.offlineFraction(at: 51), 0)
        XCTAssertNil(d.offlineFraction(at: 200), "số đo đã cũ")
    }

    func testCauseIsLinkWhenCableUnplugged() {
        var d = OutageDetector()
        _ = d.add(NetworkProbe(time: 0, latency: 5))
        _ = run(&d, [(10, nil), (13, nil)], linkUp: false)
        XCTAssertEqual(d.ongoing?.cause, .link)
    }

    func testSleepIsNotAnOutage() {
        var d = OutageDetector()
        // Mất mạng rồi máy ngủ 1 giờ: chỉ tính tới lần đo cuối trước khi ngủ.
        XCTAssertEqual(run(&d, [(0, 5), (10, nil), (13, nil), (3_600, nil)]), [NetworkOutage(time: 10, end: 13, cause: .internet)])
        XCTAssertNil(d.offlineFraction(at: 3_605), "vừa thức dậy, chưa kết luận")
        XCTAssertTrue(run(&d, [(3_610, nil), (3_620, 7)]).isEmpty, "Wi-Fi nối lại sau khi thức dậy")
        XCTAssertEqual(d.offlineFraction(at: 3_621), 0)
    }

    func testStillOfflineAfterSettling() {
        var d = OutageDetector()
        _ = run(&d, [(0, nil), (10, nil), (20, nil)])
        XCTAssertNil(d.ongoing)
        _ = run(&d, [(31, nil), (34, nil)])
        XCTAssertEqual(d.ongoing?.time, 31)
        XCTAssertEqual(d.close()?.end, 34); XCTAssertNil(d.ongoing)
    }

    func testLatencyStats() {
        let p = [10.0, 14, nil, 12].enumerated().map { NetworkProbe(time: Double($0.offset), latency: $0.element) }
        let s = LatencyStats.make(p)
        XCTAssertEqual(s?.average, 12); XCTAssertEqual(s?.worst, 14); XCTAssertEqual(s?.jitter, 3)
        XCTAssertEqual(LatencyStats.failedFraction(p), 0.25)
        XCTAssertNil(LatencyStats.make([])); XCTAssertNil(LatencyStats.make([p[0]])?.jitter)
        XCTAssertEqual(UsageLevel.forLatency(12), .normal); XCTAssertEqual(UsageLevel.forLatency(120), .warning)
    }

    private func bucket(_ t: TimeInterval, latency: Double?, offline: Double?) -> HistoryBucket {
        HistoryBucket(time: t, cpu: 0, cpuSystem: 0, memory: 0, networkIn: 0, networkOut: 0, diskRead: 0, diskWrite: 0,
                      gpu: nil, temperature: nil, power: nil, latency: latency, offline: offline)
    }

    func testStrip() {
        let slots: [HistoryBucket?] = [bucket(0, latency: 9, offline: 0), bucket(1, latency: 300, offline: 0),
                                       bucket(2, latency: nil, offline: 0.2), nil]
        XCTAssertEqual(ConnectionStrip.cells(slots, total: 4, count: 4), [.good, .slow, .down, .unknown])
        XCTAssertEqual(ConnectionStrip.cells(slots, total: 8, count: 4), [.unknown, .unknown, .slow, .down], "thiếu số liệu thì phần cũ để trống")
        XCTAssertEqual(ConnectionStrip.cells([], total: 300).count, 60)
        XCTAssertEqual(ConnectionStrip.uptimeText(ConnectionStrip.uptime([bucket(0, latency: 1, offline: 0)])!), "100%")
        XCTAssertEqual(ConnectionStrip.uptimeText(0.99999), "99,99%", "có mất mạng thì không ghi 100%")
        XCTAssertNil(ConnectionStrip.uptime([nil, bucket(0, latency: nil, offline: nil)]))
    }

    func testNewHistoryFieldsAndOldData() {
        let old = RecordLines.decode(#"{"t":60,"c":0.5,"m":0.4}"#, as: HistoryBucket.self)
        XCTAssertEqual(old.count, 1); XCTAssertNil(old[0].offline); XCTAssertNil(old[0].memoryPressure)
        var b = bucket(60, latency: 12.5, offline: 0.5); b.memoryPressure = 0.3; b.swap = 1_024
        XCTAssertEqual(RecordLines.decode(RecordLines.encode([b]), as: HistoryBucket.self), [b])
        let mean = HistoryBucket.average([b, old[0]], time: 60)
        XCTAssertEqual(mean?.latency, 12.5, "trung bình bỏ qua dữ liệu cũ thiếu trường"); XCTAssertEqual(mean?.swap, 1_024)
        let row = HistoryCSV.make([b]).split(separator: "\n")
        XCTAssertEqual(row[0].split(separator: ",", omittingEmptySubsequences: false).count,
                       row[1].split(separator: ",", omittingEmptySubsequences: false).count)
        XCTAssertTrue(row[1].hasSuffix("30.0,1024,12.5,50.0"))
    }

    func testOutageRecordTolerant() {
        let o = NetworkOutage(time: 5, end: 9, cause: .link)
        XCTAssertEqual(RecordLines.decode(RecordLines.encode([o]), as: NetworkOutage.self), [o])
        XCTAssertEqual(RecordLines.decode(#"{"t":5,"c":"kiểu mới"}"#, as: NetworkOutage.self), [NetworkOutage(time: 5, end: 5, cause: .internet)])
    }

    func testTexts() {
        let w = WiFiInfo(rssi: -52, noise: -92, channel: 149, bandCode: 2, widthCode: 4, megabits: 1_200, securityCode: 13, phyCode: 6)
        XCTAssertEqual(w.signalText, "Mạnh · -52 dBm"); XCTAssertEqual(w.channelText, "149 · 5 GHz · độ rộng 160 MHz")
        XCTAssertEqual(w.standardText, "Wi-Fi 6"); XCTAssertEqual(w.securityText, "WPA2/WPA3")
        XCTAssertEqual(Format.milliseconds(8.42), "8,4 ms"); XCTAssertEqual(Format.milliseconds(31.6), "32 ms")
        XCTAssertEqual(Format.linkSpeed(10_000_000_000), "10 Gb/s"); XCTAssertEqual(Format.linkSpeed(2_500_000_000), "2,5 Gb/s")
        XCTAssertEqual(Format.linkSpeed(100_000_000), "100 Mb/s")
        XCTAssertTrue(NetworkDetails.isVPN(interface: "utun4")); XCTAssertFalse(NetworkDetails.isVPN(interface: "en0"))
    }

    func testStorageMenuItemAndSettings() {
        XCTAssertEqual(UsageLevel.forDiskUsed(0.45), .normal)
        XCTAssertEqual(UsageLevel.forDiskUsed(0.93), .warning); XCTAssertEqual(UsageLevel.forDiskUsed(0.97), .critical)
        XCTAssertEqual(MenuBarItemKind.storage.stackLabel, "SSD")
        XCTAssertEqual(AppSettings().mode(for: .storage), .stacked)
        XCTAssertFalse(AppSettings().showsMenuBarItem(.storage), "không tự thêm ô vào thanh menu của người dùng")
        XCTAssertTrue(AppSettings.decode(Data("{}".utf8)).networkCheck)
        XCTAssertFalse(AppSettings.decode(AppSettings(networkCheck: false).encoded()).networkCheck)
    }
}
