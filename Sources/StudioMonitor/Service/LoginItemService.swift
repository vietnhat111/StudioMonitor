import StudioCore
import Foundation
import ServiceManagement

/// Bật/tắt tự mở app khi đăng nhập (macOS 13+). Trạng thái lấy trực tiếp từ hệ thống,
/// không lưu riêng, để không lệch với Cài đặt hệ thống → Mục đăng nhập.
enum LoginItemService {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Trả về thông báo lỗi để hiển thị, nil nếu thành công.
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return "Không đổi được mục đăng nhập: \(error.localizedDescription). "
                + "Hãy chắc app nằm trong thư mục Applications."
        }
    }
}
