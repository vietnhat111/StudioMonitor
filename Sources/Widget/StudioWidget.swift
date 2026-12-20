import StudioCore
import SwiftUI
import WidgetKit

/// Một mốc hiển thị của widget.
struct StudioEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPayload?
}

/// Đọc file app ghi ra; làm mới mỗi 5 phút (macOS có thể giãn ra để tiết kiệm pin).
struct StudioProvider: TimelineProvider {
    static let refresh: TimeInterval = 5 * 60

    func placeholder(in context: Context) -> StudioEntry {
        StudioEntry(date: Date(), payload: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (StudioEntry) -> Void) {
        completion(StudioEntry(date: Date(), payload: context.isPreview ? .sample : (WidgetStore.read() ?? .sample)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StudioEntry>) -> Void) {
        let now = Date()
        let entry = StudioEntry(date: now, payload: WidgetStore.read())
        completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(Self.refresh))))
    }
}

@main
struct StudioMonitorWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.kind, provider: StudioProvider()) { entry in
            StudioWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Studio Monitor")
        .description("CPU, GPU, bộ nhớ, nhiệt độ, điện năng, mạng và pin Bluetooth.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct StudioWidgetEntryView: View {
    let entry: StudioEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        StudioWidgetView(payload: entry.payload, family: family, now: entry.date)
            .containerBackground(for: .widget) {
                WidgetBackground()
            }
    }
}

