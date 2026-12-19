# Changelog

## 1.1.0
- Thanh menu kiểu iStat: mỗi chỉ số một ô riêng (CPU, GPU, RAM, Nhiệt độ, Mạng, Ổ đĩa, Quạt, Điện năng),
  bật/tắt từng ô trong Cài đặt; ô CPU/GPU/RAM có biểu đồ cột nhỏ; mạng và ổ đĩa hiện 2 dòng lên/xuống.
- Bấm vào từng ô mở bảng chi tiết riêng của ô đó kèm biểu đồ lịch sử.
- Mới: tốc độ quạt (rpm) và công suất toàn máy (W) đọc từ chip SMC, không cần quyền admin.
- Mới: tự mở khi đăng nhập máy.
- Dashboard: thêm thẻ Quạt & Điện năng, biểu đồ ổ đĩa và công suất.
- Phát hành thêm file .dmg (build 3).
- Cài đặt cũ từ 1.0 được giữ nguyên (ai đã tắt nhiệt độ trên thanh menu thì vẫn tắt).

## 1.0.0
- Thanh menu: CPU % và nhiệt độ chip; bấm vào xem nhanh CPU, GPU, RAM, ổ đĩa, mạng.
- Dashboard: tải từng nhân (E/P), bộ nhớ chi tiết (App/Wired/Nén/Cache/Swap), GPU, nhiệt độ,
  tốc độ mạng và ổ đĩa, dung lượng trống.
- Biểu đồ lịch sử ≈10 phút: CPU/GPU/RAM, nhiệt độ, mạng.
- Danh sách tiến trình tốn tài nguyên nhất (theo CPU hoặc RAM), có nút tắt tiến trình.
- Thông báo khi CPU/RAM/nhiệt độ vượt ngưỡng (vượt liên tiếp 3 lần, nghỉ 5 phút giữa hai lần báo).
- Cài đặt: chu kỳ cập nhật, ngưỡng cảnh báo, hiện nhiệt độ trên thanh menu.
