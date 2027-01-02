# Changelog

Cách đánh số: bản thử giữ nguyên số phiên bản, chỉ tăng số build (đánh dấu Pre-release, ghi ở mục "Chưa phát hành").
Khi chốt một đợt mới tăng phiên bản một lần: sửa lỗi → 1.5.x, có tính năng → 1.x, làm lại lớn → 2.0.

## Chưa phát hành
### Mới
- **GPU theo từng app**: bảng GPU, bảng tiến trình và Nhật ký cho biết app nào dùng GPU.
- **Tiến trình của hệ thống** (WindowServer, mds…) có trong bảng tiến trình và Nhật ký.
- Bảng chi tiết: vòng nhiều màu, biểu đồ cao hơn và tô đậm.
- **Cỡ chữ thanh menu** Nhỏ, Vừa, Lớn (Cài đặt → Thanh menu). Mặc định to hơn trước, hai dòng cách xa nhau hơn.
- Trang CPU ghi % của từng lõi.
- **Trang Mạng**: độ trễ và độ dao động, dải lịch sử kết nối, danh sách các lần mất kết nối trong 7 ngày kèm nguyên nhân (mất liên kết hay mất Internet), tốc độ liên kết Ethernet, router, DNS, VPN, chi tiết Wi-Fi. Tắt được ở Cài đặt → Chung → Mạng.
- **Trang Bộ nhớ**: biểu đồ áp lực bộ nhớ và biểu đồ swap.
- **Ô "SSD" trên thanh menu**: % dung lượng đã dùng, đổi màu khi sắp đầy. Bật ở Cài đặt → Thanh menu.
- File CSV có thêm cột áp lực bộ nhớ, swap, độ trễ, tỉ lệ mất kết nối.
- **Màn hình chào lần đầu mở app**: chỉ chỗ xem số liệu, chọn chỉ số hiện trên thanh menu, bật tự mở và thông báo.
- **App tự cảnh báo khi chính nó dùng CPU cao bất thường**: có thông báo và dòng nhắc ở Cài đặt → Chung, kèm nút lưu báo cáo.
- App nhẹ hơn: chỉ dựng bảng và cửa sổ khi mở, icon chỉ đọc một lần.

### Sửa lỗi
- Giảm việc khi chạy nền: cảm biến nhiệt đọc mỗi 6 giây khi không mở cửa sổ (trước là mỗi lần đo), các số SMC không đổi chỉ đọc một lần.
- Tiêu đề trang (ví dụ "CPU") đè lên nội dung khi cuộn xuống.
- Chặn vòng lặp vẽ lại thanh menu có thể làm app ngốn gần hết một lõi CPU (từ b53).
- Bộ nhớ ghi 39 GB trên máy 36 GB: RAM giờ tính 1 GB = 1024³ như Apple.
- GPU hay tụt về 0%: dùng mức trung bình giữa hai lần đọc thay cho số tức thời của driver.
- "Nóng nhất" ở Nhận xét thấp hơn thẻ Nhiệt độ: giữ lại đỉnh thật của từng phút.
- Nhãn "100%" nằm dưới đáy biểu đồ.

### Cải thiện
- Chữ trên thanh menu trắng hẳn (hoặc đen hẳn) theo nền, không còn bị xám. Dòng trên và dòng dưới cách xa hơn để dấu nặng không chạm số.
- Báo cáo phần cứng có thêm phần so hai cách đo tải GPU, CPU của chính app (tách riêng luồng giao diện), thời gian từng việc trong mỗi lần đo và số lần vẽ lại thanh menu. Khi app dùng CPU cao kéo dài, app tự ghi lại hàm nào đang chạy (lưu trên máy) để đưa vào báo cáo.
- **Rà lại toàn bộ chữ trong app**: dùng đúng thuật ngữ và thống nhất giữa các trang. Số watt gọi là "công suất", kWh gọi là "điện năng"; "bộ nhớ thống nhất", "swap", "load average", "giảm xung do nhiệt", "app chạy nền". Câu hướng dẫn ngắn và rõ hơn.
- Swap chỉ tô màu cảnh báo khi bộ nhớ thật sự căng, không tô chỉ vì có dùng swap.
- Cửa sổ chính: thanh bên liền cửa sổ, thẻ tách rõ khỏi nền, biểu đồ lớn có trục số và trục giờ.
- Thanh menu gọn và đều hơn: mặc định mỗi ô hai dòng (nhãn nhỏ, số ở dưới), căn trái, cùng cỡ chữ, làm tròn số. Màu chỉ hiện khi có cảnh báo hoặc ở biểu đồ. Ô đã tự chọn kiểu thì giữ nguyên.
- Cài đặt → Thanh menu: "Kiểu cho mọi ô" đổi tất cả một lần.

### Sửa lỗi
- Tự cập nhật đứng mãi ở "Đang cài, app sẽ tự mở lại…" khi bảng Cài đặt đang mở: app tự đóng bảng rồi thoát, và bước cài buộc đóng bản cũ nếu quá 20 giây.

## 1.6.0
### Mới
- **Giao diện mới**: thanh bên với trang riêng cho từng chỉ số, trang Tổng quan, kính Liquid Glass trên macOS 26 trở lên. Rê chuột lên biểu đồ để xem giá trị và thời điểm.
- **Nhật ký**: máy bận lúc nào, bao lâu, vì app nào; app nào dùng CPU và điện nhiều nhất hôm nay hoặc 7 ngày. Chỉ lưu trong máy, tắt hoặc xoá ở Cài đặt → Chung.
- **Báo app chạy ngầm tốn CPU**: app không mở trước mặt mà dùng từ 0,8 lõi CPU suốt 10, 30 hoặc 60 phút thì có thông báo, kèm nút "Thoát app" và "Đừng báo app này nữa".
- **AI trên máy**: model đang nạp trong Ollama và LM Studio, bộ nhớ chiếm, nút đo tốc độ (token/giây).
- **Giảm tốc vì nóng**: mức áp lực nhiệt của macOS, lịch sử từng đợt trong 7 ngày và thông báo.
- **Sức khoẻ SSD**: tuổi thọ còn lại, dự báo thời gian dùng, lượng ghi mỗi ngày, lỗi dữ liệu.
- **Tiền điện** theo biểu giá EVN từ 1/11/2026 hoặc giá tự nhập; app tốn điện nhất (phần CPU).
- **Cổng kết nối**: tốc độ đang chạy của từng cổng Thunderbolt và thiết bị USB, cảnh báo khi ổ ngoài chỉ chạy USB 2.
- **Số liệu chip**: tần số CPU và GPU, điện năng CPU, GPU, Neural Engine, bộ nhớ; băng thông bộ nhớ (ước tính).
- **Chọn nhiệt độ hiện trên thanh menu**: nóng nhất, CPU nóng nhất, CPU trung bình hoặc GPU.
- Áp lực bộ nhớ, hàng đợi CPU, tất cả cảm biến nhiệt, điện áp và dòng điện vào, tên và % tốc độ từng quạt.
- **Nhận bản thử** (Cài đặt → Cập nhật, mặc định tắt) và **báo cáo phần cứng** (Cài đặt → Chung).

### Sửa lỗi
- Nhiệt độ thấp hơn thực tế: đọc cảm biến trong từng lõi CPU và GPU thay vì ở đế chip. Lịch sử cũ vẫn là số đo ở đế chip.
- Bỏ cảm biến hiệu chuẩn (luôn khoảng 52°C) khỏi danh sách nóng nhất.
- Bảng chi tiết bị cắt phần đầu trên màn hình thấp.

### Cải thiện
- Bảng tiến trình: bấm tên cột để sắp xếp, gọn hơn.
- Tên lõi theo cách gọi của Apple Việt Nam (lõi siêu xử lý, lõi hiệu năng); số, giờ, ngày viết kiểu Việt Nam.
- Thanh menu dễ đọc hơn trên nền trong suốt.
- Bộ nhớ chỉ đổi màu cảnh báo từ 85%: macOS cố ý dùng RAM trống làm bộ đệm.

## 1.5.0
### Mới
- **Widget tuỳ chọn chỉ số**: chuột phải widget → **Sửa tiện ích** để chọn chỉ số chính, chỉ số 2, chỉ số 3 và biểu đồ 1 giờ (CPU, GPU, RAM, nhiệt độ, điện năng, mạng); bật/tắt pin Bluetooth ở cỡ lớn.
- **Widget Pin Bluetooth** riêng: vòng tròn cho từng thiết bị (chuột, bàn phím, trackpad, AirPods), đổi màu đỏ khi pin yếu.
- **Nhận xét thông minh** trên Dashboard, tự rút từ lịch sử 7 ngày:
  - CPU hôm nay bận hay nhàn hơn thường lệ, lúc nào máy nóng nhất.
  - Tổng thời gian CPU chạy trên 80%, bộ nhớ có căng không, máy có bận ban đêm không.
  - Ước tính điện năng đã dùng (kWh) trong 24 giờ.
- **Gộp ô thanh menu** (giống Combined của iStat Menus): tất cả chỉ số trong một ô, bấm vào có thanh thẻ để chuyển. Bật ở Cài đặt → Thanh menu.
- **Kiểu "Nhãn chồng"** cho từng ô: nhãn nhỏ in hoa phía trên, số phía dưới — gọn như iStat Menus 7.
- **Mạng**: báo có/mất Internet và loại kết nối (Ethernet / Wi-Fi); nút xem IP công cộng (chỉ hỏi khi bấm).
- **Xuất CSV**: nút trên Dashboard lưu lịch sử 7 ngày theo phút, mở được bằng Numbers / Excel.
- **Cảnh báo ổ đĩa sắp đầy** (mặc định khi còn trống dưới 10%, nhắc tối đa 6 giờ một lần).

### Lưu ý khi nâng cấp
- Widget đã thêm từ bản 1.4 vẫn giữ nguyên, mặc định hiện CPU / GPU / RAM như cũ.
- Cài đặt cũ được giữ; ngưỡng ổ đĩa mới dùng giá trị mặc định.

## 1.4.0
### Mới
- **Widget** cho màn hình nền và Trung tâm thông báo, 3 cỡ:
  - Nhỏ: vòng CPU, nhiệt độ chip, thanh RAM và GPU.
  - Vừa: ba vòng CPU / GPU / RAM, biểu đồ CPU 1 giờ, nhiệt độ, điện năng, tốc độ mạng.
  - Lớn: thêm biểu đồ CPU + RAM 1 giờ và pin chuột, bàn phím, AirPods.
  - Thêm widget: chuột phải lên màn hình nền → **Sửa tiện ích** → tìm "Studio Monitor".
- **Icon riêng** cho app: vòng đo gradient và biểu đồ cột trên nền xanh đậm.
- **Cửa sổ cài đặt DMG** có nền, mũi tên hướng dẫn kéo app vào Applications.

### Lưu ý khi nâng cấp
- Widget lấy số liệu từ app mỗi phút; app cần đang chạy (thanh menu) thì widget mới cập nhật. macOS tự làm mới widget khoảng mỗi 5 phút.
- Nếu đã bật repo Public, bản 1.3 sẽ tự cập nhật lên bản này.

## 1.3.0
### Mới
- **Tự cập nhật**: app tự kiểm tra bản mới trên GitHub mỗi 6 giờ, tải về, kiểm tra chữ ký, gỡ bản cũ, cài bản mới và tự mở lại — chỉ vài giây. Có lỗi thì bản cũ được giữ nguyên.
  - Sau khi cập nhật, cửa sổ "Có gì mới" hiện ghi chú của bản vừa cài.
  - Tắt/bật trong Cài đặt → Cập nhật; có nút "Kiểm tra ngay" và "Cập nhật ngay".
- **Lịch sử dài hạn**: chọn xem biểu đồ 10 phút, 1 giờ, 1 ngày hoặc 1 tuần ngay trên bảng bấm ra và Dashboard.
  - Số liệu được lưu theo phút trong 7 ngày, tắt máy hay khởi động lại vẫn còn.
  - Lúc máy ngủ hoặc app tắt, biểu đồ để trống thay vì nối thẳng.
- **Pin Bluetooth**: ô mới hiện pin thấp nhất của chuột, bàn phím, trackpad, AirPods (từng bên và hộp sạc).
  - Thông báo khi pin dưới ngưỡng (mặc định 20%), mỗi lần sạc chỉ báo một lần.
- **Tuỳ biến thanh menu**: kéo thả hoặc bấm mũi tên để đổi thứ tự các ô; mỗi ô chọn kiểu riêng: Đầy đủ, Hình + số, Chỉ số, Chỉ hình.

### Cải thiện
- Cài đặt chia thành 4 thẻ: Thanh menu, Cảnh báo, Chung, Cập nhật.
- Nút "Cài đặt" trong bảng bấm ra mở thẳng thẻ Cập nhật khi có bản mới; chân bảng có nhãn báo bản mới.
- Đỉnh và trung bình trên các thẻ tính theo khoảng thời gian đang chọn.

### Lưu ý khi nâng cấp
- Mọi cài đặt cũ được giữ nguyên. Ai đã tắt biểu đồ nhỏ ở bản 1.1/1.2 thì các ô chuyển sang kiểu "Chỉ số".
- Lần này cần cài tay một lần (hoặc bấm đúp `install_local.command`); từ bản 1.3 trở đi app tự cập nhật.

## 1.2.0
- Giao diện làm lại toàn bộ:
  - Thanh menu có màu (tắt được trong Cài đặt): cột lịch sử mờ dần cho CPU/GPU, vòng tròn cho RAM,
    icon nhiệt độ đổi màu theo mức nóng, icon quạt và điện; số chuyển cam/đỏ khi quá tải.
  - Bảng bấm ra: vòng đo gradient, biểu đồ vùng tô màu, CPU tách người dùng / hệ thống,
    cột từng nhân P/E, thanh RAM chia màu (Ứng dụng, Wired, Nén, Cache) và mức áp lực bộ nhớ,
    danh sách app nặng nhất kèm icon, danh sách cảm biến nóng nhất có tên dễ hiểu,
    mạng hiển thị tổng đã tải trong phiên, giao diện mạng và địa chỉ IP.
  - Dashboard: tên máy, chip, số nhân, RAM, phiên bản macOS, thời gian máy đã chạy;
    các ô cùng phong cách; bảng tiến trình có thanh mức CPU/RAM.
- Nút Cài đặt ngay trong bảng bấm ra.
- Ảnh giao diện được chụp tự động mỗi lần build để soát lỗi hiển thị.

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
