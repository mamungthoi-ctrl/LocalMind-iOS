# LocalMind AI — Ứng dụng AI Local 100% Offline cho iOS

**LocalMind AI** là ứng dụng chat AI chạy hoàn toàn trực tiếp trên iPhone bằng **llama.cpp + Apple Metal GPU** (định dạng model **GGUF**), được tinh chỉnh đặc biệt cho các dòng **iPhone RAM 4GB (iPhone 11 / 12 hoặc cũ hơn, iOS 16+)**.

## Tính năng nổi bật

- **100% Offline trên iPhone**: Chạy trực tiếp model `.gguf` bằng `llama.cpp` + tăng tốc **Apple Metal GPU** (có nút tắt về CPU nếu cần).
- **Bảo vệ RAM cho iPhone 4GB**:
  - Bật sẵn `use_mmap = true`, `use_mlock = false`, mặc định `Context Length = 1024` và `n_batch = 256`.
  - Hiển thị **RAM khả dụng trực tiếp** ngay trên thanh trạng thái (`os_proc_available_memory()`).
  - Tự động cắt gọn lịch sử cũ nếu vượt ngữ cảnh và tự bảo vệ khi iOS gửi cảnh báo thiếu RAM (`didReceiveMemoryWarning`).
- **Tùy chỉnh AI chuyên sâu**:
  - Chỉnh **System Prompt** + 4 mẫu dựng sẵn (*Trợ lý Tiếng Việt, Lập trình viên, Tóm tắt ngắn gọn, Dịch Anh – Việt*).
  - Chỉnh **Temperature**, **Top-P**, **Top-K**, **Context Length** (`512 / 1024 / 2048 / 4096`), **Max Output Tokens**, **GPU Layers**, **CPU Threads**.
  - Đo & hiển thị tốc độ **tokens/giây (tok/s)** trực tiếp khi AI đang gõ và lưu kèm dưới mỗi câu trả lời.
- **Quản lý Model GGUF linh hoạt**:
  - Tải 1 chạm các model nhẹ đã chọn lọc sẵn từ Hugging Face (`Qwen2.5 0.5B`, `Qwen2.5 1.5B`, `Llama 3.2 1B`, `SmolLM2 360M`).
  - Nhập file `.gguf` bất kỳ từ ứng dụng **Tệp (Files)** hoặc dán URL `.gguf` trực tiếp.
- **Trải nghiệm Chat hiện đại**: Streaming chữ mượt (xử lý chuẩn UTF-8 đa byte cho tiếng Việt có dấu), render Markdown + khung Code có nút Copy 1 chạm, lưu nhiều đoạn chat có tìm kiếm.

---

## Cách xuất file `.ipa` tự động (Không cần máy Mac)

Dự án đã tích hợp sẵn **GitHub Actions** tại [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml). Hệ thống sẽ tự dùng máy chủ **macOS miễn phí của GitHub** để tải `llama.xcframework`, biên dịch bản Release cho chip `arm64` và đóng gói ra file **`LocalMind-iOS-unsigned.ipa`**.

### Bước 1: Đưa thư mục dự án lên GitHub
1. Tạo một repository mới trên [GitHub](https://github.com/new) (để **Public** để dùng GitHub Actions macOS miễn phí không giới hạn phút).
2. Tải toàn bộ các tệp và thư mục trong `APP AI` lên repository (bao gồm thư mục ẩn `.github/workflows/build-ipa.yml`, `project.yml`, và thư mục `LocalMind/`).
   - *Mẹo nhanh trên Windows (nếu chưa cài Git)*: Dùng **GitHub Desktop** (kéo thả thư mục `APP AI` rồi bấm *Publish repository*), hoặc cài Git và chạy:
     ```powershell
     git init -b main
     git add .
     git commit -m "Initial LocalMind AI iOS app"
     git remote add origin https://github.com/<ten-tai-khoan>/<ten-repo>.git
     git push -u origin main
     ```

### Bước 2: Tải file `.ipa`
1. Mở tab **Actions** trên repository GitHub của bạn.
2. Chọn workflow **Build LocalMind iOS IPA** (nếu chưa tự chạy, bấm **Run workflow**).
3. Chờ khoảng **2–4 phút** để hoàn tất, sau đó kéo xuống mục **Artifacts** và bấm tải **`LocalMind-iOS-unsigned-IPA`** (giải nén sẽ được file `LocalMind-iOS-unsigned.ipa`).

### Bước 3: Cài `.ipa` lên iPhone
Vì bạn đã bật **Chế độ nhà phát triển (Developer Mode)**, bạn có thể cài trực tiếp `LocalMind-iOS-unsigned.ipa` bằng một trong các công cụ quen thuộc:
- **Sideloadly** (trên Windows — cắm cáp USB, kéo thả file `.ipa`, nhập Apple ID, bấm Start).
- **AltStore / SideStore** (ký và tự làm mới qua Wi-Fi).
- **ESign / Scarlet / TrollStore** (nếu máy hỗ trợ chứng chỉ doanh nghiệp hoặc TrollStore).

---

## Hướng dẫn chạy lần đầu trên iPhone (RAM 4GB)

1. Mở **LocalMind AI**, bấm vào nút **Chọn Model AI** ở thanh trên cùng.
2. Tải **Qwen2.5 0.5B Instruct (~398 MB)** để test cực nhanh trước, hoặc **Qwen2.5 1.5B Instruct (~986 MB)** nếu muốn tiếng Việt tự nhiên nhất.
3. Chờ tải xong → bấm **Nạp** → quay lại màn hình Chat và sử dụng **100% offline** (kể cả khi bật Chế độ máy bay).
4. Nếu bạn đã có file `.gguf` sẵn trên iPhone, bấm **Nhập file .gguf từ ứng dụng Tệp (Files)**.
