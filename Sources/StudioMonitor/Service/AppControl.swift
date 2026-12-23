import AppKit
import StudioCore

/// Hỏi và điều khiển app đang chạy qua NSWorkspace. Gọi trên main thread.
enum AppControl {
    /// Tên app đang mở trước mặt, cùng cách đặt tên với danh sách tiến trình.
    static var frontmostName: String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return AppIdentity.name(bundlePath: AppIdentity.bundlePath(executable: app.bundleURL?.path),
                                process: app.localizedName ?? "")
    }

    /// Yêu cầu app tự thoát như bấm ⌘Q: app vẫn được hỏi lưu việc đang dở. false = app không còn chạy.
    @discardableResult
    static func quit(path: String) -> Bool {
        let running = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == path }
        running.forEach { $0.terminate() }
        return !running.isEmpty
    }
}
