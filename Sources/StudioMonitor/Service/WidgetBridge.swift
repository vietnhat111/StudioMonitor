import Foundation
import StudioCore
import WidgetKit

/// Ghi dữ liệu cho widget và nhắc macOS làm mới widget (có giới hạn tần suất để không bị hệ thống hạn chế).
final class WidgetBridge {
    private let queue = DispatchQueue(label: "studio.monitor.widget", qos: .utility)
    private var lastReload = Date.distantPast
    /// Không nhắc làm mới widget dày hơn mức này.
    private static let minReloadInterval: TimeInterval = 5 * 60

    /// Gọi trên main thread.
    func publish(_ payload: WidgetPayload) {
        guard let data = payload.encoded() else { return }
        let url = WidgetStore.fileURL
        queue.async {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
        let now = Date()
        guard now.timeIntervalSince(lastReload) >= Self.minReloadInterval else { return }
        lastReload = now
        queue.async { WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.kind) }
    }
}
