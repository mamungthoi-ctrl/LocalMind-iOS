# STM32Link — Điều khiển & Giám sát STM32 qua Hotspot từ iPhone

Kiến trúc hệ thống:

```text
[ STM32 ] <--- USB (COM/UART) ---> [ Laptop (Python Server) ] <--- Hotspot ---> [ App STM32Link (iPhone) ]
```

## Tính năng chính

1. **Dashboard cảm biến & Biểu đồ thời gian thực**:
   - Tự động phân tích dữ liệu UART dạng **JSON** (`{"temp":28.5,"hum":64,"volt":3.31}`) lẫn **Key=Value** (`TEMP=28.5,HUM=64,RPM=1200`).
   - Tự tạo thẻ thông số (Min/Max/Giá trị hiện tại) và vẽ biểu đồ thời gian thực bằng Apple `Charts`.
2. **Bảng điều khiển linh hoạt (Controls)**:
   - 4 công tắc **LED / Relay** (nhấn giữ vào nút để đổi tên và chuỗi lệnh UART ON/OFF khớp với firmware STM32 của bạn).
   - 2 thanh trượt **PWM / Servo / Tốc độ** có giới hạn tốc độ gửi (~60ms) để kéo mượt không nghẽn UART.
   - Nút **DỪNG KHẨN CẤP (`STOP`)** và danh sách **Nút lệnh nhanh (Macros)** tùy biến.
3. **Serial Terminal (Console UART)**:
   - Hiển thị luồng **RX / TX / SYS** có dấu thời gian, phân màu rõ ràng, chọn ký tự kết thúc dòng (`\n`, `\r\n`, không thêm), tự cuộn & chép log.
4. **Điều khiển cổng COM trên Laptop từ xa + Giả lập STM32**:
   - Từ màn hình iPhone có thể quét danh sách cổng `COM` trên Laptop, chọn `Baudrate` (`9600` → `921600`), mở/đóng cổng COM, hoặc bật **Chế độ giả lập STM32 (Mock Mode)** để test ngay cả khi chưa cắm mạch.

## Hướng dẫn sử dụng nhanh

### 1. Chạy Python Server trên Laptop Windows
- Mở thư mục `STM32Link\python-server\` và bấm đúp **`start_server.bat`** (hoặc chạy `python server.py`).
- Màn hình sẽ in ra địa chỉ **IP Laptop** (ví dụ `172.20.10.2` khi nối Hotspot iPhone, hoặc `192.168.137.1` khi Laptop phát Mobile Hotspot).

### 2. Kết nối từ App iPhone (`STM32Link-iOS-unsigned.ipa`)
- Cài file `STM32Link-iOS-unsigned.ipa` lên iPhone qua Sideloadly.
- Mở app **STM32Link** → tab **Kết nối** → nhập IP Laptop hiện trên màn hình Python Server → bấm **Kết nối tới Laptop Server**.
- Chọn cổng **COM** của STM32 + **Baudrate** → bấm **Mở cổng COM** (hoặc bấm **Bật chế độ giả lập STM32** để thử ngay).
