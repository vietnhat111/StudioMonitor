# Studio Monitor

App theo dõi máy cho Mac Apple Silicon (viết cho Mac Studio M5), chạy trên thanh menu + cửa sổ dashboard.

## Cài đặt
1. Vào tab **Releases**, tải file `StudioMonitor-x.y.z-bN.zip`, giải nén, kéo `StudioMonitor.app` vào **Applications**.
2. App chỉ ký ad-hoc nên lần đầu macOS sẽ chặn. Mở Terminal chạy:
   ```
   xattr -dr com.apple.quarantine /Applications/StudioMonitor.app
   ```
   (hoặc mở app một lần, rồi vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Vẫn mở**).
3. Mở app: các ô số liệu xuất hiện trên thanh menu (không có icon ở Dock). Chọn ô nào hiện trong Dashboard → Cài đặt.

## Cấu trúc
- `Sources/StudioCore` — lõi logic thuần (tính toán, cảnh báo, định dạng, cài đặt), có unit test.
- `Sources/StudioMonitor/Service` — đọc số liệu từ macOS (mach, sysctl, IOKit), chạy trên hàng đợi nền.
- `Sources/StudioMonitor/Data` — lưu cài đặt.
- `Sources/StudioMonitor/UI` — giao diện SwiftUI.
- `Sources/StudioMonitor/App` — điểm khởi động và điều phối.

## Build
- Tự động: mỗi lần push lên `main`, GitHub Actions chạy test, build và tạo Release.
- Trên máy: `swift test && bash scripts/build_app.sh` (cần Xcode / Command Line Tools).
- Phiên bản khai báo duy nhất trong file `VERSION`; số build = số lần chạy CI.

## Giới hạn
- Nhiệt độ dùng API riêng của Apple (IOHIDEventSystem); nếu macOS đổi API, mục này hiện "—".
- Tiến trình của hệ thống/người dùng khác có thể không đọc được khi không có quyền admin.
- Quạt và công suất đọc từ SMC; nếu macOS chặn, mục này hiện "—".
- Chưa có: Neural Engine, pin thiết bị Bluetooth.

## Đánh phiên bản
- Phiên bản khai báo duy nhất trong file `VERSION`; số build = số lần chạy CI.
- **Bản thử**: commit có `[beta]` → GitHub Pre-release, giữ nguyên số phiên bản, ghi chú lấy từ mục `## Chưa phát hành` của CHANGELOG.
- **Bản chính thức**: khi chốt đợt, đổi `VERSION` (sửa lỗi → x.y.z+1, tính năng → x.y+1, làm lại lớn → x+1), đổi tiêu đề `## Chưa phát hành` thành số phiên bản, commit có `[release]`.
- App tự cập nhật mặc định chỉ nhận bản chính thức; bật "Nhận bản thử" trong Cài đặt → Cập nhật để nhận cả bản thử.
