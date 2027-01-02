import Foundation
import StudioCore
import UserNotifications

/// Gửi thông báo macOS khi vượt ngưỡng.
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    enum RunawayAction { case open, quit(path: String), ignore(name: String) }

    /// Người dùng bấm vào thông báo app chạy ngầm; gọi trên main thread.
    var onRunawayAction: ((RunawayAction) -> Void)?

    private enum Runaway {
        static let category = "runaway", quittableCategory = "runaway.quittable"
        static let quit = "quit", ignore = "ignore"
        static let nameKey = "name", pathKey = "path"
    }

    /// Bấm vào thông báo "app dùng CPU cao"; gọi trên main thread.
    var onOpenDiagnostics: (() -> Void)?
    private static let selfCategory = "self.heavy"

    private var authorized = false
    private var requested = false

    /// Đăng ký nút trên thông báo. Gọi sớm lúc mở app để không lỡ lần bấm mở app.
    func registerActions() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let quit = UNNotificationAction(identifier: Runaway.quit, title: "Thoát app")
        let ignore = UNNotificationAction(identifier: Runaway.ignore, title: "Bỏ qua app này")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.selfCategory, actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: Runaway.category, actions: [ignore], intentIdentifiers: []),
            UNNotificationCategory(identifier: Runaway.quittableCategory, actions: [quit, ignore], intentIdentifiers: []),
        ])
    }

    func postRunaway(_ app: RunawayApp) {
        var info = [Runaway.nameKey: app.name]
        if let path = app.path { info[Runaway.pathKey] = path }
        send(id: "runaway.\(app.name)", title: "\(app.name) chạy nền dùng nhiều CPU",
             body: "Trung bình \(app.coresText) trong \(ThrottleReport.duration(app.duration)) khi chạy nền.",
             category: app.canQuit ? Runaway.quittableCategory : Runaway.category, userInfo: info)
    }

    /// App đang mở vẫn hiện thông báo.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let action = Self.action(response.actionIdentifier, category: content.categoryIdentifier, info: content.userInfo)
        let isSelf = content.categoryIdentifier == Self.selfCategory
        DispatchQueue.main.async {
            if isSelf { self.onOpenDiagnostics?() }
            if let action { self.onRunawayAction?(action) }
            completionHandler()
        }
    }

    private static func action(_ id: String, category: String, info: [AnyHashable: Any]) -> RunawayAction? {
        guard category == Runaway.category || category == Runaway.quittableCategory else { return nil }
        switch id {
        case UNNotificationDefaultActionIdentifier: return .open
        case Runaway.quit: return (info[Runaway.pathKey] as? String).map { .quit(path: $0) }
        case Runaway.ignore: return (info[Runaway.nameKey] as? String).map { .ignore(name: $0) }
        default: return nil
        }
    }

    func requestAuthorizationIfNeeded() {
        guard !requested else { return }
        requested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { self.authorized = granted }
        }
    }

    func post(_ kinds: [AlertKind], snapshot: MetricsSnapshot) {
        for kind in kinds {
            send(id: "alert.\(kind.rawValue)", title: AlertText.title(kind), body: AlertText.body(kind, snapshot))
        }
    }

    func postLowBattery(_ device: BluetoothDevice, percent: Int) {
        send(id: "battery.\(device.name)", title: "Pin \(device.name) sắp hết",
             body: "Còn \(percent)%. Hãy sạc sớm để không bị ngắt kết nối.")
    }

    func postSelfHeavy(_ fraction: Double) {
        send(id: "self.heavy", title: "Studio Monitor dùng CPU cao bất thường",
             body: SelfUsage.warning(fraction) + " Bấm để mở Cài đặt.", category: Self.selfCategory)
    }

    func postUpdated(to version: String) {
        send(id: "update.done", title: "Studio Monitor đã cập nhật", body: "Đang chạy bản \(version). Bấm vào ô trên thanh menu → Cài đặt → Cập nhật để xem có gì mới.")
    }

    private func send(id: String, title: String, body: String, category: String = "", userInfo: [String: String] = [:]) {
        guard authorized else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = userInfo
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

/// Nội dung thông báo — một chỗ cho chữ hiển thị.
enum AlertText {
    static func title(_ kind: AlertKind) -> String {
        switch kind {
        case .cpu: return "CPU đang tải cao"
        case .memory: return "Bộ nhớ gần đầy"
        case .temperature: return "Nhiệt độ chip cao"
        case .disk: return "Ổ đĩa sắp đầy"
        case .throttling: return "Máy đang giảm xung do nhiệt"
        }
    }

    static func body(_ kind: AlertKind, _ s: MetricsSnapshot) -> String {
        switch kind {
        case .cpu: return "Tải CPU: \(Format.percent(s.cpuTotal))"
        case .memory: return "Đã dùng \(Format.memory(s.memory.used)) / \(Format.memory(s.memory.total))"
        case .temperature: return "Nhiệt độ chip: \(Format.celsius(s.temperatures.primary))"
        case .throttling:
            return "Nhiệt độ chip \(Format.celsius(s.temperatures.primary)), CPU \(Format.percent(s.cpuTotal)). Kiểm tra khe thoát gió và các app đang tải nặng."
        case .disk:
            return "Chỉ còn trống \(s.diskSpace.map { Format.bytes($0.free) } ?? Format.placeholder). Nên xoá bớt dữ liệu để macOS hoạt động ổn định."
        }
    }
}
