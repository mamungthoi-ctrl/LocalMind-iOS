# LocalMind AI 2.0 — Ứng dụng AI Đa phương thức, Suy luận & Tạo ảnh AI cho iOS

**LocalMind AI 2.0** là ứng dụng AI chạy trực tiếp trên iPhone bằng **llama.cpp + Apple Metal GPU + Apple Vision + CoreImage Metal**, mang phong cách giao diện hiện đại (Dark Violet Atmospheric Glassmorphism) và tích hợp đầy đủ:
- **Chat AI Offline & Đa phương thức (Vision OCR + Phân tích ảnh & tài liệu PDF/Code)**
- **Suy luận sâu (`💡 Thinking Mode <think>...</think>`)**
- **Tạo ảnh AI (`🎨 Phòng tranh AI / Image Studio` & Tạo ảnh trực tiếp trong Chat)**
- **LM Link (Kết nối máy chủ AI PC / LM Studio / Ollama qua Wi-Fi & Hotspot)**

---

## Điểm mới nổi bật trong bản 2.0

1. **Giao diện Atmospheric Violet & Sidebar trượt mượt mà**:
   - Màn hình chính với hiệu ứng chuyển sắc tím – đen sâu, nút chọn Model nhanh dạng Popover kính mờ (`Gemma 4 Mobile E2B >`, `Ternary Bonsai`, `LFM 3`, `Qwen 3.5`, `LM Link`).
   - Ngăn kéo lịch sử trượt từ bên trái (`SidebarDrawerView`) với thanh tìm kiếm nhanh, lối tắt **Phòng tranh AI** và nút mở **Cài đặt**.
   - Dải thẻ gợi ý 2 dòng thông minh & menu `+` đa năng: **Đính kèm ảnh**, **Chụp ảnh**, **Đính kèm tệp**, **Bật suy luận sâu (`💡`)**, **Tạo ảnh AI (`🎨`)**.

2. **Quản lý Mô hình theo Dòng (Model Families) kèm Huy hiệu Năng lực**:
   - Đầy đủ 9 dòng mô hình nổi bật: **Bonsai (PrismML)**, **Gemma 4 (Google)**, **LFM 3 (Liquid AI)**, **LFM 2.5**, **MiniCPM 5 (OpenBMB)**, **Qwen 3.5**, **Ministral 3 (Mistral AI)**, **SmolLM 3 (Hugging Face)**, **Granite 4.0 (IBM)** cùng mục **Mô hình phiên bản cũ** và **Mô hình thử nghiệm (DeepSeek R1 Distill)**.
   - Gắn nhãn trực quan: `✨ Mới`, `💡 Suy luận`, `👁️ Thị giác`, `💮 Đề xuất`, `👑 Tốt nhất`.
   - Hiển thị **Dung lượng đã dùng**, nút **Xóa tất cả mô hình**, nhập file `.gguf` từ ứng dụng **Tệp (Files)** hoặc tải từ URL Hugging Face bất kỳ.

3. **Chức năng Tạo ảnh AI (`🎨 Phòng tranh AI & Tạo ảnh trong Chat`)**:
   - Tạo ảnh trực tiếp ngay trong khung chat (chọn `Tạo ảnh AI trong Chat` ở menu `+` hoặc gõ *"Tạo cho tôi bức tranh..."*, *"Vẽ ảnh..."*, `/image ...`) hoặc mở **Phòng tranh AI (Studio)** chuyên biệt.
   - Hỗ trợ **8 phong cách nghệ thuật** (*Tự động, Chân thực 8K, Anime / Ghibli, Cyberpunk Neon, Digital Art 3D, Tranh sơn dầu, Màu nước, Pixel Art*) và **4 tỷ lệ khung hình** (`1:1`, `9:16`, `16:9`, `4:3`).
   - Kiến trúc **3 Engine kết xuất lai (Hybrid)**:
     - **Flux AI Engine**: Tạo ảnh nghệ thuật & nhiếp ảnh độ phân giải cao.
     - **LM Link Server**: Kết xuất ảnh qua GPU máy tính nếu đang nối LM Link.
     - **Apple Metal Offline Art**: Vẽ tranh cảnh quan/cyberpunk bằng CoreGraphics & CoreImage Metal Shaders **100% offline** ngay cả khi bật Chế độ máy bay.
   - Xem ảnh toàn màn hình (phóng to đa điểm), **Lưu vào Thư viện Ảnh iPhone**, **Chia sẻ** hoặc quản lý trong thư viện ảnh đã tạo.

4. **Thị giác Máy tính Offline (`👁️ Apple Vision OCR & Scene Analysis`) & Đọc tài liệu**:
   - Đính kèm ảnh từ Thư viện hoặc Chụp ảnh trực tiếp: hệ thống tự động quét văn bản đa ngôn ngữ (Tiếng Việt, Anh, Trung...), nhận diện bối cảnh/vật thể và màu sắc chủ đạo bằng chip Apple Neural Engine để mọi model GGUF đều hiểu và trả lời được về bức ảnh 100% offline.
   - Đính kèm tài liệu `.pdf`, `.txt`, `.md`, `.json`, `.csv`, `.py`, `.swift` để tóm tắt và hỏi đáp.

5. **Nâng cấp Trí thông minh Engine GGUF (`LlamaEngine`)**:
   - Bổ sung bộ lọc **Min-P (`0.05`)** và **Repeat Penalty (`1.12`)** giúp các mô hình nhỏ (`0.5B – 3B`) trên iPhone không bị lặp từ và trả lời tiếng Việt mạch lạc, thông minh hơn hẳn.
   - Hỗ trợ thẻ suy luận **`<think>...</think>`** hiển thị dưới dạng hộp **"💡 Quá trình suy luận"** có thể đóng/mở gọn gàng.
