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
        for kind in kinds {
            send(id: "alert.\(kind.rawValue)", title: AlertText.title(kind), body: AlertText.body(kind, snapshot))
        }
    }

    func postLowBattery(_ device: BluetoothDevice, percent: Int) {
        send(id: "battery.\(device.name)", title: "Pin \(device.name) sắp hết",
             body: "Còn \(percent)%. Hãy sạc sớm để không bị ngắt kết nối.")
    }

    func postUpdated(to version: String) {
        send(id: "update.done", title: "Studio Monitor đã cập nhật", body: "Đang chạy bản \(version). Bấm vào ô trên thanh menu → Cài đặt → Cập nhật để xem có gì mới.")
    }

    private func send(id: String, title: String, body: String) {
        guard authorized else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

/// Nội dung thông báo — một chỗ cho chữ hiển thị.
enum AlertText {
    static func title(_ kind: AlertKind) -> String {
        switch kind {
        case .cpu: return "CPU đang tải cao"
        case .memory: return "RAM sắp đầy"
        case .temperature: return "Máy đang nóng"
        case .disk: return "Ổ đĩa sắp đầy"
        case .throttling: return "Máy đang bị giảm tốc vì nóng"
        }
    }

    static func body(_ kind: AlertKind, _ s: MetricsSnapshot) -> String {
        switch kind {
        case .cpu: return "Tải CPU: \(Format.percent(s.cpuTotal))"
        case .memory: return "Đã dùng \(Format.bytes(s.memory.used)) / \(Format.bytes(s.memory.total))"
        case .temperature: return "Nhiệt độ chip: \(Format.celsius(s.temperatures.primary))"
        case .throttling:
            return "Nhiệt độ chip \(Format.celsius(s.temperatures.primary)), CPU \(Format.percent(s.cpuTotal)). Kiểm tra khe thoát gió hoặc app đang chạy nặng."
        case .disk:
            return "Chỉ còn trống \(s.diskSpace.map { Format.bytes($0.free) } ?? Format.placeholder). Hãy dọn bớt để máy chạy ổn định."
        }
    }
}
