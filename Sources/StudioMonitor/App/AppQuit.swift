import AppKit

/// Thoát app chắc chắn. macOS bỏ qua lệnh thoát khi cửa sổ đang mở bảng con (vd Cài đặt),
/// nên phải đóng các bảng con trước. Gọi trên main thread.
enum AppQuit {
    /// Lưu dữ liệu dở nếu phải thoát thẳng.
    static var beforeForcedExit: (() -> Void)?

    /// Chờ bảng con đóng xong rồi mới thoát.
    private static let sheetCloseDelay: TimeInterval = 0.4
    /// Quá thời gian này mà chưa thoát được thì lưu dữ liệu rồi thoát thẳng.
    private static let forceDelay: TimeInterval = 3

    static func quit() {
        for window in NSApp.windows {
            if let sheet = window.attachedSheet { window.endSheet(sheet) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + forceDelay) {
            beforeForcedExit?()
            exit(0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + sheetCloseDelay) { NSApp.terminate(nil) }
    }
}
