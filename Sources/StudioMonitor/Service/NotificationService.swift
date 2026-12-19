import Foundation
import StudioCore
import UserNotifications

/// Gửi thông báo macOS khi vượt ngưỡng.
final class NotificationService {
    private var authorized = false
    private var requested = false

    func requestAuthorizationIfNeeded() {
        guard !requested else { return }
        requested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { self.authorized = granted }
        }
    }

    func post(_ kinds: [AlertKind], snapshot: MetricsSnapshot) {
        guard authorized else { return }
        for kind in kinds {
            let content = UNMutableNotificationContent()
            content.title = AlertText.title(kind)
            content.body = AlertText.body(kind, snapshot)
            content.sound = .default
            let request = UNNotificationRequest(identifier: "alert.\(kind.rawValue)", content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }
}

/// Nội dung thông báo — một chỗ cho chữ hiển thị.
enum AlertText {
    static func title(_ kind: AlertKind) -> String {
        switch kind {
        case .cpu: return "CPU đang tải cao"
        case .memory: return "RAM sắp đầy"
        case .temperature: return "Máy đang nóng"
        }
    }

    static func body(_ kind: AlertKind, _ s: MetricsSnapshot) -> String {
        switch kind {
        case .cpu: return "Tải CPU: \(Format.percent(s.cpuTotal))"
        case .memory: return "Đã dùng \(Format.bytes(s.memory.used)) / \(Format.bytes(s.memory.total))"
        case .temperature: return "Nhiệt độ chip: \(Format.celsius(s.temperatures.primary))"
        }
    }
}
