# Changelog

Cách đánh số: bản thử giữ nguyên số phiên bản, chỉ tăng số build (đánh dấu Pre-release, ghi ở mục "Chưa phát hành").
Khi chốt một đợt mới tăng phiên bản một lần: sửa lỗi → 1.5.x, có tính năng → 1.x, làm lại lớn → 2.0.

## Chưa phát hành
### Mới
- **Giao diện mới (Liquid Glass)**:
  - Dashboard có **thanh bên**: Tổng quan, Tất cả, và trang riêng cho CPU, Bộ nhớ, GPU, Nhiệt độ, Mạng, Ổ đĩa, Điện & Quạt, Pin Bluetooth.
  - **Tổng quan**: 4 thẻ số chính (bấm để mở trang chi tiết), biểu đồ "Hoạt động" gộp CPU/GPU/Bộ nhớ, nhận xét, tiến trình.
  - **Tất cả**: mọi chỉ số trên một trang như giao diện cũ.
  - **Rê chuột lên biểu đồ** để xem đúng giá trị và thời điểm.
  - Một màu nhấn theo Cài đặt hệ thống; xanh/cam/đỏ chỉ để báo mức độ. Thẻ kính bo góc lớn, thanh tiêu đề trong suốt.
  - Popover có số chính cỡ lớn, nút chân dạng viên thuốc.
- **Kênh bản thử**: Cài đặt → Cập nhật → "Nhận bản thử (Pre-release)". Mặc định tắt — app chỉ tự cập nhật lên bản chính thức.

- **Học từ Stats**:
  - CPU: tên cụm nhân đúng theo chip (M5: "Siêu nhân" + "Hiệu năng", dòng máy "6S + 12P"), tải trung bình 1/5/15 phút, thời gian máy đã chạy.
  - Bộ nhớ: áp lực bộ nhớ kèm % (vd "Thấp · 31%").
  - Ổ đĩa: tổng đã đọc/ghi từ lúc bật máy, nhiệt độ SSD, tiến trình đọc/ghi nhiều nhất (popover + cột "Ổ đĩa" trong bảng tiến trình).
  - Nhiệt độ: trang Nhiệt độ có "Tất cả cảm biến" theo nhóm CPU / SoC / SSD, mỗi nhóm có trung bình và nóng nhất.
  - Điện: điện áp, dòng điện, công suất nguồn vào (DC In).
  - Quạt: hiện % so với tốc độ tối đa.

- **Theo dõi giảm tốc vì nóng**: mức áp lực nhiệt của macOS, lịch sử 7 ngày từng đợt (lúc nào, bao lâu, nhiệt độ, quạt, CPU hay GPU gây ra) và thông báo khi máy bị giảm tốc.
- **Sức khoẻ SSD**: tuổi thọ còn lại, dự báo dùng được thêm bao lâu, lượng ghi mỗi ngày, lỗi dữ liệu, số lần tắt đột ngột.
- **Tiền điện**: quy ra đồng theo biểu giá EVN 5 bậc từ 1/11/2026 hoặc giá tự nhập; bảng "App tốn điện nhất" tính bằng watt (phần CPU).
- **Trang Cổng kết nối**: tốc độ thật của từng cổng Thunderbolt và thiết bị USB, cảnh báo khi ổ ngoài chỉ chạy USB 2.
- **Báo cáo phần cứng** (Cài đặt → Chung): lưu số liệu thô vào thư mục Tải về để kiểm tra app đọc đúng.
- **Số liệu chip nâng cao** (bật/tắt ở Cài đặt → Chung): tần số từng cụm CPU và GPU, điện năng CPU / GPU / Neural Engine / RAM — đọc qua IOReport, không cần quyền quản trị.
- **Điện năng đã dùng** trong khoảng đang xem (Wh / kWh) ở trang Điện.
- **Tên quạt**: đọc tên từ SMC; Mac có 2 quạt hiện "Quạt trái / Quạt phải".

- **Nhật ký** (trang mới):
  - "Lúc máy bận": ghi lại mỗi lần CPU hoặc GPU tải cao, máy nóng, quạt quay nhanh; lúc nào, bao lâu, app nào gây ra. Giữ 7 ngày.
  - "App dùng nhiều nhất" hôm nay hoặc 7 ngày: thời gian CPU, điện và tiền điện, gộp tiến trình con về đúng app.
  - Tắt hoặc xoá ở Cài đặt → Chung. Chỉ lưu trong máy.
- **Báo app chạy ngầm tốn CPU**: app không mở trước mặt mà dùng trung bình từ 0,8 lõi CPU suốt 10, 30 hoặc 60 phút thì có thông báo, kèm nút "Thoát app" và "Đừng báo app này nữa". Lưu 7 ngày ở trang Nhật ký. Chỉnh ở Cài đặt → Cảnh báo.
- **AI trên máy** (trang mới): model đang nạp trong Ollama và LM Studio, bộ nhớ chiếm, nút đo tốc độ (token/giây) và lịch sử các lần đo.
- **Chọn nhiệt độ hiện trên thanh menu**: nóng nhất, CPU nóng nhất, CPU trung bình hoặc GPU.
- **Băng thông bộ nhớ** (ước tính): tổng, CPU và GPU, trên trang Bộ nhớ. Cần chip có hỗ trợ.

### Sửa lỗi
- Điện năng CPU trên M5 Max hiện 0,00 W: đọc đúng kênh của từng cụm lõi; không đọc được thì ẩn thay vì báo 0.
- **Nhiệt độ thấp hơn thực tế nhiều độ**: trước đây app đọc cảm biến ở đế chip rồi gọi là "Nhân CPU". Nay đọc cảm biến trong từng nhân CPU và GPU (M1–M5), khớp với Stats. Lịch sử cũ vẫn là số đo ở đế chip.
- Bỏ cảm biến "Hiệu chuẩn" (luôn khoảng 52°C) khỏi danh sách nóng nhất.
- Thanh nhiệt độ bị lệch khỏi dòng chữ khi danh sách đổi thứ tự.
- Tần số trên M5 Pro/Max: cụm "Hiệu năng" dùng bảng tần số riêng, bản b20–b21 có thể hiện sai.
- Điện năng CPU trên M5 có thể luôn là 0 W: thêm nguồn đọc dự phòng.

### Cải thiện
- Giao diện: kính thật của macOS 26 trở lên cho thanh bên và thanh công cụ; mỗi bảng chỉ còn một số chính; trang chi tiết chia hai cột; các đường trong một biểu đồ có màu khác hẳn nhau.
- Bảng tiến trình: bấm tên cột để sắp xếp, nút tắt chỉ hiện khi rê chuột, bỏ các số 0.
- Chữ: "Siêu nhân" thành "Siêu xử lý" theo cách gọi của Apple Việt Nam, "nhân" thành "lõi", bỏ chữ viết tắt "TB", rút gọn phần Cài đặt, số thập phân dùng dấu phẩy.
- Thanh menu: nhãn "CPU", "RAM" rõ hơn trên thanh menu trong suốt; biểu đồ cột có khung nền nên luôn thấy được kể cả khi tải thấp.
- Bộ nhớ chỉ đổi màu cảnh báo từ 85% (đỏ từ 95%): macOS cố ý dùng RAM trống làm bộ đệm, 70% là bình thường.
- Đánh số phiên bản chậm lại: các lần làm thử chỉ tăng số build; số phiên bản chỉ tăng khi chốt một đợt.
- Kiểm tra cập nhật đọc danh sách bản phát hành, chọn đúng bản mới nhất theo kênh (chính thức / bản thử).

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
