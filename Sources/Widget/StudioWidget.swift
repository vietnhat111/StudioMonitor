import AppIntents
import StudioCore
import SwiftUI
import WidgetKit

// MARK: - Cấu hình người dùng chọn (chuột phải widget → Sửa tiện ích)

extension WidgetMetric: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Chỉ số"
    static var caseDisplayRepresentations: [WidgetMetric: DisplayRepresentation] = [
        .cpu: "CPU", .gpu: "GPU", .memory: "Bộ nhớ (RAM)", .temperature: "Nhiệt độ chip",
        .power: "Điện năng", .network: "Mạng (tải xuống)",
    ]
}

struct StudioWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Chọn chỉ số"
    static var description = IntentDescription("Chọn các chỉ số và biểu đồ hiển thị trên widget.")

    @Parameter(title: "Chỉ số chính", default: .cpu) var first: WidgetMetric
    @Parameter(title: "Chỉ số 2", default: .gpu) var second: WidgetMetric
    @Parameter(title: "Chỉ số 3", default: .memory) var third: WidgetMetric
    @Parameter(title: "Biểu đồ 1 giờ", default: .cpu) var chart: WidgetMetric
    @Parameter(title: "Hiện pin Bluetooth (cỡ lớn)", default: true) var showBattery: Bool

    var layout: WidgetLayout {
        WidgetLayout(metrics: [first, second, third], chart: chart, showBattery: showBattery)
    }
}

// MARK: - Dòng thời gian

struct StudioEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPayload?
    var layout: WidgetLayout = .standard
}

enum WidgetRefresh {
    /// Làm mới mỗi 5 phút (macOS có thể giãn ra để tiết kiệm năng lượng).
    static let interval: TimeInterval = 5 * 60
    static var next: Date { Date().addingTimeInterval(interval) }
}

struct StudioProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StudioEntry {
        StudioEntry(date: Date(), payload: .sample)
    }

    func snapshot(for configuration: StudioWidgetIntent, in context: Context) async -> StudioEntry {
        StudioEntry(date: Date(), payload: context.isPreview ? .sample : (WidgetStore.read() ?? .sample),
                    layout: configuration.layout)
    }

    func timeline(for configuration: StudioWidgetIntent, in context: Context) async -> Timeline<StudioEntry> {
        let entry = StudioEntry(date: Date(), payload: WidgetStore.read(), layout: configuration.layout)
        return Timeline(entries: [entry], policy: .after(WidgetRefresh.next))
    }
}

struct BatteryProvider: TimelineProvider {
    func placeholder(in context: Context) -> StudioEntry { StudioEntry(date: Date(), payload: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (StudioEntry) -> Void) {
        completion(StudioEntry(date: Date(), payload: context.isPreview ? .sample : (WidgetStore.read() ?? .sample)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StudioEntry>) -> Void) {
        completion(Timeline(entries: [StudioEntry(date: Date(), payload: WidgetStore.read())],
                            policy: .after(WidgetRefresh.next)))
    }
}

// MARK: - Widget

struct StudioMonitorWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetStore.kind, intent: StudioWidgetIntent.self, provider: StudioProvider()) { entry in
            StudioEntryView(entry: entry)
        }
        .configurationDisplayName("Studio Monitor")
        .description("CPU, GPU, bộ nhớ, nhiệt độ, điện năng, mạng — chọn chỉ số bằng Sửa tiện ích.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct BatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.batteryKind, provider: BatteryProvider()) { entry in
            BatteryEntryView(entry: entry)
        }
        .configurationDisplayName("Pin Bluetooth")
        .description("Pin chuột, bàn phím, trackpad, AirPods đang kết nối.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct StudioWidgets: WidgetBundle {
    var body: some Widget {
        StudioMonitorWidget()
        BatteryWidget()
    }
}

private struct StudioEntryView: View {
    let entry: StudioEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        StudioWidgetView(payload: entry.payload, family: family, now: entry.date, layout: entry.layout)
            .containerBackground(for: .widget) { WidgetBackground() }
    }
}

private struct BatteryEntryView: View {
    let entry: StudioEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BatteryWidgetView(payload: entry.payload, family: family, now: entry.date)
            .containerBackground(for: .widget) { WidgetBackground() }
    }
}
