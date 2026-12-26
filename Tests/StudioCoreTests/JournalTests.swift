@testable import StudioCore
import XCTest

final class JournalTests: XCTestCase {
    private func snap(_ t: TimeInterval, cpu: Double = 0.05, fan: Double = 1_000, seconds: Double = 2,
                      _ processes: [ProcessUsage] = []) -> MetricsSnapshot {
        MetricsSnapshot(timestamp: Date(timeIntervalSince1970: t), cpuTotal: cpu, cores: [],
                        memory: MemoryUsage(total: 1, used: 0, app: 0, wired: 0, compressed: 0, cached: 0),
                        swapUsed: 0, memoryFreePercent: nil, gpu: nil, network: .zero, disk: .zero, diskSpace: nil,
                        temperatures: TemperatureClassifier.summarize([]), processes: processes,
                        fans: [FanReading(id: 0, rpm: fan, minRPM: 1_000, maxRPM: 3_000)], processSeconds: seconds)
    }

    private let xcode = ProcessUsage(pid: 1, name: "swift-frontend", cpuPercent: 400, memoryBytes: 0, watts: 10,
                                     appPath: "/Applications/Xcode.app")

    func testAppIdentityUsesOutermostApp() {
        let helper = "/Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"
        let path = AppIdentity.bundlePath(executable: helper)
        XCTAssertEqual(path, "/Applications/Google Chrome.app")
        XCTAssertEqual(AppIdentity.name(bundlePath: path, process: "Google Chrome Helper"), "Google Chrome")
        XCTAssertNil(AppIdentity.bundlePath(executable: "/usr/libexec/rapportd"))
        XCTAssertNil(AppIdentity.bundlePath(executable: nil))
        XCTAssertEqual(AppIdentity.name(bundlePath: nil, process: "rapportd"), "rapportd")
        XCTAssertEqual(AppIdentity.name(bundlePath: nil, process: "com.apple.WebKit.WebContent"), "Safari và nội dung web")
    }

    func testSpikeRecordedWithCause() {
        var d = SpikeDetector()
        for t in stride(from: 0.0, to: 10, by: 2) { XCTAssertNil(d.add(snap(t))) }
        for t in stride(from: 10.0, through: 30, by: 2) { XCTAssertNil(d.add(snap(t, cpu: 0.8, [xcode]))) }
        XCTAssertEqual(d.ongoing?.apps.first?.name, "Xcode")
        var done: SpikeEpisode?
        for t in stride(from: 32.0, through: 60, by: 2) { done = d.add(snap(t)) ?? done }
        XCTAssertEqual(done?.time, 10); XCTAssertEqual(done?.end, 30)
        XCTAssertEqual(done?.reasons, [.cpu]); XCTAssertEqual(done?.title, "CPU tải cao")
        XCTAssertEqual(done?.apps.first?.cores ?? 0, 4, accuracy: 0.01)
        XCTAssertEqual(done?.cause, "Xcode (4,0 lõi)")
        XCTAssertNil(d.ongoing)
    }

    func testShortBlipIgnoredAndShortDipJoined() {
        var d = SpikeDetector()
        _ = d.add(snap(0, cpu: 0.9)); _ = d.add(snap(2, cpu: 0.9))
        for t in stride(from: 4.0, through: 40, by: 2) { XCTAssertNil(d.add(snap(t)), "gai nhọn 2 giây không ghi") }
        for t in [100.0, 104, 108] { _ = d.add(snap(t, cpu: 0.9)) }
        _ = d.add(snap(116))
        _ = d.add(snap(120, cpu: 0.9))
        XCTAssertEqual(d.close()?.end, 120, "hạ xuống ngắn vẫn là một đợt")
    }

    func testSleepClosesEpisodeAndFanCounts() {
        var d = SpikeDetector()
        for t in [0.0, 5, 10] { _ = d.add(snap(t, fan: 2_500)) }
        let done = d.add(snap(5_000))
        XCTAssertEqual(done?.end, 10); XCTAssertEqual(done?.reasons, [.fan])
        XCTAssertEqual(done?.title, "Quạt quay nhanh")
        XCTAssertEqual(done?.cause, "Không xác định được app, có thể do tiến trình của macOS")
    }

    func testGPUEpisodeDoesNotBlameCPUApp() {
        let old = SpikeEpisode(time: 0, end: 60, reasons: [.gpu, .fan], peakCPU: 0.3, apps: [SpikeApp(name: "Mail", cores: 3)])
        XCTAssertEqual(old.cause, "Không xác định được app dùng GPU", "không đổ cho app chỉ dùng CPU")
        let new = SpikeEpisode(time: 0, end: 60, reasons: [.gpu], peakCPU: 0.3, apps: [SpikeApp(name: "Mail", cores: 3)],
                               gpuApps: [SpikeApp(name: "Final Cut Pro", cores: 0.82), SpikeApp(name: "Dock", cores: 0.01)])
        XCTAssertEqual(new.cause, "Final Cut Pro (GPU 82%)")
    }

    func testUsageRecorderSlicesAndRank() {
        var r = AppUsageRecorder()
        XCTAssertNil(r.add([xcode], seconds: 0, at: 0), "mẫu đầu chưa có khoảng thời gian")
        XCTAssertNil(r.partial)
        var slices: [AppUsageSlice] = []
        for t in stride(from: 10.0, through: 1_200, by: 10) {
            let small = ProcessUsage(pid: 2, name: "rapportd", cpuPercent: 0.01, memoryBytes: 0)
            if let s = r.add([xcode, small], seconds: 10, at: t) { slices.append(s) }
        }
        XCTAssertEqual(slices.count, 2)
        XCTAssertEqual(slices[0].apps.keys.sorted(), ["Xcode"], "app dùng quá ít thì bỏ")
        let total = AppUsageTotal.rank(slices, since: 0, limit: 5)
        XCTAssertEqual(total[0].cpuSeconds, 4_800, accuracy: 0.1)
        XCTAssertEqual(total[0].wattHours, 12_000 / 3_600, accuracy: 0.001)
        XCTAssertEqual(total[0].path, "/Applications/Xcode.app")
        XCTAssertEqual(AppUsageTotal.rank(slices, since: 600, limit: 5)[0].cpuSeconds, 2_400, accuracy: 0.1)
        XCTAssertNil(r.flush())
    }

    func testRecordsRoundTripAndSkipBadLines() {
        let e = SpikeEpisode(time: 100, end: 160, reasons: [.cpu, .temperature], peakCPU: 0.9, apps: [SpikeApp(name: "A", cores: 2)])
        let text = RecordLines.encode([e]) + "hỏng\n{}\n"
        XCTAssertEqual(RecordLines.decode(text, as: SpikeEpisode.self), [e])
        XCTAssertEqual(e.title, "CPU tải cao, nhiệt độ cao")
        XCTAssertEqual(RecordLines.pruned([e], now: 1_000, keep: 500), [])
        XCTAssertEqual(RecordLines.pruned([e], now: 200, keep: 500), [e])
        XCTAssertTrue(AppSettings.decode(Data("{}".utf8)).journalEnabled, "cài đặt cũ thiếu khoá thì bật")
    }

    func testOllama() {
        let list = #"{"models":[{"name":"gemma3:12b","size":8100000000,"size_vram":8100000000,"context_length":4096,"details":{"parameter_size":"12.2B","quantization_level":"Q4_K_M"}},{"size":1}]}"#
        let models = LocalAIProtocol.models(.ollama, Data(list.utf8))
        XCTAssertEqual(models, [LocalAIModel(engine: .ollama, key: "gemma3:12b", name: "gemma3:12b", bytes: 8_100_000_000,
                                             contextLength: 4_096, detail: "12.2B · Q4_K_M")])
        let reply = Data(#"{"done":true,"eval_count":259,"eval_duration":4232710000}"#.utf8)
        let r = LocalAIProtocol.speed(models![0], reply, at: 5)
        XCTAssertEqual(r?.tokensPerSecond ?? 0, 61.19, accuracy: 0.01); XCTAssertEqual(r?.tokens, 259)
        XCTAssertNil(LocalAIProtocol.speed(models![0], Data(#"{"eval_count":3,"eval_duration":0}"#.utf8), at: 5))
        XCTAssertNil(LocalAIProtocol.models(.ollama, Data("<html>".utf8)))
        let body = (try? JSONSerialization.jsonObject(with: LocalAIProtocol.benchmarkBody(models![0])!)) as? [String: Any]
        XCTAssertEqual(body?["stream"] as? Bool, false)
    }

    func testLMStudioOnlyLoadedLLM() {
        let list = #"{"models":[{"type":"llm","key":"a","display_name":"Gemma 4","size_bytes":17000000000,"params_string":"26B","quantization":{"name":"4bit"},"loaded_instances":[{"id":"a:1","config":{"context_length":8192}}]},{"type":"llm","key":"b","display_name":"B","loaded_instances":[]},{"type":"embedding","key":"c","loaded_instances":[{"id":"c"}]}]}"#
        let models = LocalAIProtocol.models(.lmStudio, Data(list.utf8)) ?? []
        XCTAssertEqual(models.map(\.key), ["a:1"]); XCTAssertEqual(models[0].detail, "26B · 4bit")
        let r = LocalAIProtocol.speed(models[0], Data(#"{"stats":{"tokens_per_second":57.7,"total_output_tokens":128}}"#.utf8), at: 1)
        XCTAssertEqual(r?.tokensPerSecond, 57.7); XCTAssertEqual(r?.model, "Gemma 4")
        XCTAssertEqual(AISpeedResult.format(57.7), "58 token/giây")
    }
}
