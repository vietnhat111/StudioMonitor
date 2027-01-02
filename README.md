# Studio Monitor

App theo dõi máy Mac trên thanh menu, giao diện tiếng Việt, miễn phí.

![Studio Monitor](docs/anh-bia.png)

**[Tải bản mới nhất](https://github.com/vietnhat111/StudioMonitor/releases/latest)** · Mac Apple Silicon (M1 trở lên) · macOS 13 trở lên, widget cần macOS 14

## App làm được gì

- **Thanh menu tự chọn:** CPU, GPU, RAM, nhiệt độ, mạng, ổ đĩa, dung lượng SSD, quạt, công suất, pin Bluetooth. Có ba cỡ chữ.
- **Nhật ký tải cao:** ghi lại lúc CPU, GPU hoặc nhiệt độ lên cao và app nào liên quan, giữ 7 ngày.
- **Cảnh báo app chạy nền** dùng nhiều CPU kéo dài, thoát app ngay từ thông báo.
- **Mạng:** độ trễ và các lần mất kết nối, phân biệt mất liên kết với mất Internet.
- **Tiền điện** của máy theo biểu giá EVN hoặc giá tự nhập.
- **AI trên máy:** model đang ở trong bộ nhớ của Ollama và LM Studio, đo tốc độ token/giây.
- **Phần cứng:** tuổi thọ SSD, tốc độ thật của từng cổng USB và Thunderbolt, giảm xung do nhiệt, tần số từng cụm lõi.
- **Biểu đồ** 10 phút, 1 giờ, 1 ngày, 1 tuần, xuất được file CSV. Có widget.

## Cài đặt

1. Tải file `.dmg` ở mục [Releases](https://github.com/vietnhat111/StudioMonitor/releases/latest), mở ra và kéo app vào **Applications**.
2. Mở app. Lần đầu macOS sẽ chặn, vì app chưa đăng ký xác thực với Apple (cần tài khoản trả phí hằng năm).
3. Vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật**, kéo xuống dưới và bấm **Vẫn mở**.
4. Không thấy số trên thanh menu thì vào **Cài đặt hệ thống → Thanh menu** và bật Studio Monitor (macOS 26 trở lên).

Chưa yên tâm thì anh chị có thể đọc mã nguồn hoặc tự build theo hướng dẫn bên dưới.

## Quyền riêng tư

App không có quảng cáo, không cần tài khoản và không gửi số liệu của máy đi đâu. Lịch sử và nhật ký chỉ lưu trên máy. App chỉ kết nối mạng trong các trường hợp sau:

| Kết nối tới | Để làm gì | Khi nào | Tắt được không |
|---|---|---|---|
| api.github.com | Kiểm tra bản mới | Mỗi 6 giờ | Có, Cài đặt → Cập nhật |
| 1.1.1.1 (Cloudflare), dự phòng 8.8.8.8 (Google) | Đo độ trễ, không kèm dữ liệu | Mỗi 10 giây, 3 giây khi mở trang Mạng | Có, Cài đặt → Chung → Mạng |
| api.ipify.org | Lấy địa chỉ IP công cộng | Chỉ khi bấm nút | Không bấm thì không gọi |
| localhost | Đọc Ollama và LM Studio trên chính máy này | Khi xem trang AI | Không ra Internet |

Khi app tự thấy mình dùng CPU cao bất thường, nó ghi tên các hàm đang chạy vào một file trên máy. File này chỉ rời máy khi bạn tự lưu báo cáo phần cứng và gửi đi.

## Giới hạn đã biết

- Mới dùng thật trên **Mac Studio M5 Max**. Các dòng máy khác có thể thiếu hoặc sai một vài chỉ số, rất mong được báo lại.
- Không chạy trên Mac Intel.
- Tần số, công suất chip và nhiệt độ dùng API riêng của Apple, có thể ngừng chạy sau một bản cập nhật macOS.
- Băng thông bộ nhớ, tuổi thọ SSD còn lại và tiền điện là số ước tính.
- Không điều khiển tốc độ quạt.

## Báo lỗi và góp ý

Mở [Issues](https://github.com/vietnhat111/StudioMonitor/issues), ghi đời máy và phiên bản macOS. Nếu số liệu có vẻ sai, đính kèm file từ **Cài đặt → Chung → Lưu báo cáo phần cứng vào thư mục Tải về**. Báo cáo không chứa số sê-ri, địa chỉ IP hay tên app đang chạy. Báo cáo có ghi tên các thiết bị USB đang cắm, nên xem qua trước khi gửi.

## Dành cho lập trình viên

Viết bằng Swift và SwiftUI, với sự hỗ trợ của Claude (AI của Anthropic).

- `Sources/StudioCore`: logic thuần, có unit test
- `Sources/StudioMonitor/Service`: đọc số liệu từ macOS trên hàng đợi nền
- `Sources/StudioMonitor/Data`: lưu cài đặt, lịch sử, nhật ký
- `Sources/StudioMonitor/UI`: giao diện
- `Sources/StudioMonitor/App`: khởi động và điều phối

Build trên máy: cài Xcode và XcodeGen, rồi chạy `swift test && bash scripts/build_app.sh`.

Cảm ơn dự án mã nguồn mở [Stats](https://github.com/exelban/stats) đã là nguồn tham khảo.

## Giấy phép

[MIT](LICENSE): được dùng, sửa và chia sẻ tự do, miễn là giữ dòng ghi tên tác giả.
