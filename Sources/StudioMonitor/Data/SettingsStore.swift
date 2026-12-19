import Foundation
import StudioCore

/// Lưu cài đặt dạng JSON trong UserDefaults. Đổi cấu trúc: giữ nguyên khoá,
/// AppSettings tự điền mặc định cho trường thiếu nên dữ liệu cũ vẫn đọc được.
final class SettingsStore {
    private static let key = "settings.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> AppSettings {
        AppSettings.decode(defaults.data(forKey: Self.key))
    }

    func save(_ settings: AppSettings) {
        guard let data = settings.encoded() else { return }
        defaults.set(data, forKey: Self.key)
    }
}
