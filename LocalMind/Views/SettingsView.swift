import SwiftUI

/// Redesigned "Cài đặt" (`设置`) matching the video (00:09 - 00:13 & 00:23 - 00:31):
/// - Siri Shortcuts Banner Card
/// - Section "Ứng dụng" ("应用"): Quản lý mô hình, LM Link, Cá nhân hóa, Phòng tranh AI, Hiện bàn phím khi mở ứng dụng, Xóa lịch sử trò chuyện
/// - Section "Giới thiệu" ("关于"): Điều khoản & Điều kiện, Chính sách bảo mật, Giấy phép, Phiên bản
struct SettingsView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var store: ConversationStore
    @ObservedObject var modelManager: ModelManager

    var onOpenModelManager: () -> Void
    var onOpenLMLink: () -> Void
    var onOpenImageStudio: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showSiriBanner = true
    @State private var showClearHistoryConfirm = false
    @State private var showTermsSheet = false
    @State private var showPrivacySheet = false
    @State private var showLicensesSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.06)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // 1. Siri Shortcuts Top Banner Card (matching video 00:09)
                        if showSiriBanner {
                            siriShortcutsBanner
                        }

                        // 2. Section "Ứng dụng" ("应用")
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Ứng dụng")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white.opacity(0.5))
                                .padding(.horizontal, 12)

                            VStack(spacing: 0) {
                                // Quản lý mô hình
                                Button {
                                    onOpenModelManager()
                                } label: {
                                    settingsRow(icon: "cube", title: "Quản lý mô hình", trailingText: "\(modelManager.localModels.count) đã tải")
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                // LM Link
                                Button {
                                    onOpenLMLink()
                                } label: {
                                    settingsRow(
                                        icon: "link",
                                        title: "LM Link",
                                        trailingText: viewModel.lmLinkConnected ? "Đã kết nối" : "PC / LAN"
                                    )
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                // Cá nhân hóa ("个性化" -> pushes to PersonalizationView matching video 00:25)
                                NavigationLink {
                                    PersonalizationView(viewModel: viewModel, store: store)
                                } label: {
                                    settingsRow(icon: "person", title: "Cá nhân hóa")
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                // Phòng tranh AI (Tạo ảnh)
                                Button {
                                    onOpenImageStudio()
                                } label: {
                                    settingsRow(
                                        icon: "wand.and.stars",
                                        title: "Phòng tranh AI (Tạo ảnh)",
                                        trailingText: "\(viewModel.imageGenerator.gallery.count) ảnh"
                                    )
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                // Hiện bàn phím khi mở ứng dụng ("启动时显示键盘")
                                HStack(spacing: 14) {
                                    Image(systemName: "keyboard")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white.opacity(0.85))
                                        .frame(width: 24)

                                    Text("Hiện bàn phím khi mở ứng dụng")
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundColor(.white)

                                    Spacer()

                                    Toggle("", isOn: $store.settings.showKeyboardOnLaunch)
                                        .labelsHidden()
                                        .tint(.green)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)

                                rowDivider

                                // Xóa lịch sử trò chuyện ("删除对话历史")
                                Button {
                                    showClearHistoryConfirm = true
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(Color(red: 0.96, green: 0.26, blue: 0.32))
                                            .frame(width: 24)

                                        Text("Xóa lịch sử trò chuyện")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(Color(red: 0.96, green: 0.26, blue: 0.32))

                                        Spacer()
                                    }
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 15)
                                }
                                .buttonStyle(.plain)
                            }
                            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }

                        // 3. Section "Giới thiệu" ("关于")
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Giới thiệu")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white.opacity(0.5))
                                .padding(.horizontal, 12)

                            VStack(spacing: 0) {
                                Button {
                                    showTermsSheet = true
                                } label: {
                                    settingsRow(icon: "doc.text", title: "Điều khoản & Điều kiện")
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                Button {
                                    showPrivacySheet = true
                                } label: {
                                    settingsRow(icon: "lock", title: "Chính sách bảo mật")
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                Button {
                                    showLicensesSheet = true
                                } label: {
                                    settingsRow(icon: "checkmark.shield", title: "Giấy phép mã nguồn mở")
                                }
                                .buttonStyle(.plain)

                                rowDivider

                                HStack(spacing: 14) {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white.opacity(0.65))
                                        .frame(width: 24)

                                    Text("Phiên bản 2.0.0 (200100)")
                                        .font(.system(size: 16))
                                        .foregroundColor(.white.opacity(0.55))

                                    Spacer()
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 15)
                            }
                            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }

                        // Footer signature
                        HStack {
                            Spacer()
                            Text("Thiết kế tối ưu cho iPhone • Apple Metal & llama.cpp 💜")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.45))
                            Spacer()
                        }
                        .padding(.top, 6)
                        .padding(.bottom, 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                }
            }
            .confirmationDialog(
                "Xóa toàn bộ lịch sử các cuộc trò chuyện trên máy?",
                isPresented: $showClearHistoryConfirm,
                titleVisibility: .visible
            ) {
                Button("Xóa toàn bộ lịch sử", role: .destructive) {
                    viewModel.stopGeneration()
                    store.deleteAllConversations()
                }
                Button("Hủy", role: .cancel) {}
            }
            .sheet(isPresented: $showTermsSheet) {
                LegalInfoSheet(
                    title: "Điều khoản & Điều kiện",
                    content: """
                    1. Chạy trực tiếp trên thiết bị (On-Device AI):
                    LocalMind AI thực thi các mô hình ngôn ngữ lớn (GGUF) trực tiếp trên phần cứng iPhone thông qua Apple Metal và llama.cpp.

                    2. Trách nhiệm nội dung:
                    Các phản hồi văn bản và hình ảnh do mô hình AI sinh ra chỉ mang tính chất tham khảo. Người dùng cần kiểm chứng các thông tin quan trọng liên quan đến y tế, pháp lý, tài chính hoặc kỹ thuật.

                    3. Bản quyền mô hình:
                    Mỗi mô hình tải về từ Hugging Face (Gemma, Qwen, LFM, Bonsai, Llama, SmolLM, Granite) tuân theo giấy phép gốc của nhà phát triển tương ứng.
                    """
                )
            }
            .sheet(isPresented: $showPrivacySheet) {
                LegalInfoSheet(
                    title: "Chính sách bảo mật",
                    content: """
                    • 100% Quyền riêng tư trên thiết bị:
                    Toàn bộ lịch sử trò chuyện, tệp đính kèm, dữ liệu quét OCR của Apple Vision và các mô hình GGUF được lưu trữ cục bộ trong bộ nhớ riêng của ứng dụng trên iPhone.

                    • Không thu thập dữ liệu:
                    LocalMind AI không thu thập, không theo dõi và không tải các cuộc trò chuyện cá nhân của bạn lên bất kỳ máy chủ theo dõi nào.

                    • Kết nối tùy chọn (LM Link & Flux Cloud):
                    Chỉ khi bạn chủ động bật LM Link hoặc dùng tính năng tạo ảnh đám mây Flux, yêu cầu đó mới được gửi tới địa chỉ máy chủ do bạn chỉ định.
                    """
                )
            }
            .sheet(isPresented: $showLicensesSheet) {
                LegalInfoSheet(
                    title: "Giấy phép mã nguồn mở",
                    content: """
                    LocalMind AI được xây dựng dựa trên các công nghệ mở tuyệt vời:
                    • llama.cpp / ggml (MIT License) — Georgi Gerganov & cộng đồng ggml-org
                    • Apple Metal, Accelerate, Vision & CoreImage Frameworks
                    • Hugging Face Model Hub (Qwen, Google Gemma, Liquid AI LFM, PrismML Bonsai, Meta Llama, IBM Granite)
                    """
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Subviews

    private var siriShortcutsBanner: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.cyan, .purple, .pink],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 42, height: 42)
                Image(systemName: "waveform")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Phím tắt Siri")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                Text("Sử dụng Siri để đặt câu hỏi bằng giọng nói. Sau khi gọi Siri, hãy nói \"Hey LocalMind AI\" để bắt đầu.")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.62))
                    .lineSpacing(2)
            }

            Spacer(minLength: 4)

            Button {
                withAnimation {
                    showSiriBanner = false
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
        )
    }

    private func settingsRow(icon: String, title: String, trailingText: String? = nil) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
                .frame(width: 24)

            Text(title)
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(.white)

            Spacer()

            if let trailing = trailingText {
                Text(trailing)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.45))
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.35))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }

    private var rowDivider: some View {
        Divider()
            .background(Color.white.opacity(0.08))
            .padding(.horizontal, 18)
    }
}

// MARK: - Personalization Screen ("个性化" - Matching Video 00:25)

struct PersonalizationView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var store: ConversationStore
    @Environment(\.dismiss) private var dismiss

    private let contextChoices = [512, 1024, 2048, 4096]
    private let maxTokenChoices = [256, 512, 768, 1024, 2048]

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 1. Enable Custom Instructions Toggle ("启用自定义")
                    HStack {
                        Text("Bật tùy chỉnh")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                        Spacer()
                        Toggle("", isOn: $store.settings.customInstructionsEnabled)
                            .labelsHidden()
                            .tint(.green)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13)
                    .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    // 2. Custom Instructions Card ("自定义指令" with 0/1,000 counter + role presets)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Chỉ dẫn tùy chỉnh")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(.horizontal, 8)

                        // Quick Role Presets
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(SystemPromptPreset.presets) { preset in
                                    Button {
                                        store.settings.systemPrompt = preset.prompt
                                    } label: {
                                        Label(preset.name, systemImage: preset.icon)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(Color(red: 0.82, green: 0.65, blue: 1.0))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(Color.purple.opacity(0.18))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        ZStack(alignment: .bottomTrailing) {
                            TextEditor(text: Binding(
                                get: { store.settings.systemPrompt },
                                set: { newVal in
                                    store.settings.systemPrompt = String(newVal.prefix(1000))
                                }
                            ))
                            .scrollContentBackground(.hidden)
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                            .frame(minHeight: 135)
                            .padding(12)
                            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                            Text("\(store.settings.systemPrompt.count)/1,000")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.38))
                                .padding(.trailing, 16)
                                .padding(.bottom, 12)
                        }
                    }

                    // 3. Temperature Dropdown Card ("温度" - Matching Video 00:25)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Nhiệt độ (Temperature)")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)

                            Spacer()

                            Picker("Nhiệt độ", selection: $store.settings.temperaturePreset) {
                                ForEach(TemperaturePreset.allCases) { preset in
                                    Text(preset.rawValue).tag(preset)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.white.opacity(0.75))
                            .onChange(of: store.settings.temperaturePreset) { newPreset in
                                if let val = newPreset.numericValue {
                                    store.settings.temperature = val
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                        if store.settings.temperaturePreset == .custom {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Giá trị Temperature")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.7))
                                    Spacer()
                                    Text(String(format: "%.2f", store.settings.temperature))
                                        .font(.caption.monospacedDigit().bold())
                                        .foregroundColor(.purple)
                                }
                                Slider(value: $store.settings.temperature, in: 0.0...1.5, step: 0.05)
                                    .tint(.purple)
                            }
                            .padding(14)
                            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        Text("Kiểm soát mức độ ngẫu nhiên của câu trả lời. Giá trị thấp giúp AI tập trung và chính xác hơn; giá trị cao giúp AI sáng tạo và đa dạng hơn.")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.45))
                            .lineSpacing(2)
                            .padding(.horizontal, 8)
                    }

                    // 4. Advanced Hardware & Context Tuning
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Phần cứng & Bộ nhớ (Apple Metal)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.5))
                            .padding(.horizontal, 8)

                        VStack(spacing: 0) {
                            HStack {
                                Text("Độ dài ngữ cảnh (Context)")
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                Spacer()
                                Picker("Context", selection: $store.settings.contextLength) {
                                    ForEach(contextChoices, id: \.self) { ctx in
                                        Text("\(ctx) tokens").tag(ctx)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(.purple)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)

                            Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 18)

                            HStack {
                                Text("Độ dài trả lời tối đa")
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                Spacer()
                                Picker("Max Output", selection: $store.settings.maxOutputTokens) {
                                    ForEach(maxTokenChoices, id: \.self) { tok in
                                        Text("\(tok) tokens").tag(tok)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(.purple)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)

                            Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 18)

                            HStack {
                                Text("Tăng tốc GPU Apple Metal")
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                Spacer()
                                Toggle("", isOn: $store.settings.useMetalGPU)
                                    .labelsHidden()
                                    .tint(.green)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)

                            Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 18)

                            HStack {
                                Text("Chống lặp từ (Repeat Penalty)")
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                Spacer()
                                Text(String(format: "%.2f", store.settings.repeatPenalty))
                                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                                    .foregroundColor(.purple)
                            }
                            .padding(.horizontal, 18)
                            .padding(.top, 12)

                            Slider(value: $store.settings.repeatPenalty, in: 1.0...1.35, step: 0.02)
                                .tint(.purple)
                                .padding(.horizontal, 18)
                                .padding(.bottom, 12)
                        }
                        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Cá nhân hóa")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Lưu") {
                    viewModel.applyUpdatedSettings()
                    dismiss()
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
            }
        }
    }
}

// MARK: - LM Link Configuration Sheet

struct LMLinkSettingsSheet: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var store: ConversationStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.06)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image(systemName: "network")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(.purple)
                                Text("LM Link — Kết nối PC / Máy chủ AI")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            Text("Kết nối iPhone với máy tính chạy LM Studio, Ollama, llama.cpp server qua Wi-Fi / Hotspot hoặc API OpenAI để chạy các mô hình 7B–70B và tạo ảnh GPU.")
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.6))
                                .lineSpacing(3)
                        }
                        .padding(16)
                        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                        VStack(alignment: .leading, spacing: 12) {
                            Text("Địa chỉ Máy chủ (Base URL)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white.opacity(0.6))

                            TextField("http://192.168.1.100:1234/v1", text: $store.lmLinkConfig.baseURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 15, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.35))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            // Quick URL Presets
                            HStack(spacing: 8) {
                                Button("LM Studio (:1234)") {
                                    store.lmLinkConfig.baseURL = "http://192.168.1.100:1234/v1"
                                }
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.1))
                                .foregroundColor(.white)
                                .clipShape(Capsule())

                                Button("Ollama (:11434)") {
                                    store.lmLinkConfig.baseURL = "http://192.168.1.100:11434/v1"
                                }
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.1))
                                .foregroundColor(.white)
                                .clipShape(Capsule())

                                Button("Hotspot iPhone") {
                                    store.lmLinkConfig.baseURL = "http://172.20.10.2:1234/v1"
                                }
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.1))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                            }

                            Text("API Key (Tùy chọn - để trống nếu dùng LAN)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white.opacity(0.6))
                                .padding(.top, 4)

                            SecureField("sk-...", text: $store.lmLinkConfig.apiKey)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 15))
                                .foregroundColor(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.35))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .padding(16)
                        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                        // Connect & Discover Models Button
                        Button {
                            viewModel.testAndConnectLMLink()
                        } label: {
                            HStack(spacing: 8) {
                                if viewModel.isTestingLMLink {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: viewModel.lmLinkConnected ? "checkmark.circle.fill" : "bolt.horizontal.circle.fill")
                                }
                                Text(viewModel.lmLinkConnected ? "Đã kết nối LM Link (Quét lại Model)" : "Kiểm tra & Kết nối LM Link")
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(viewModel.lmLinkConnected ? Color.green.opacity(0.75) : Color.purple)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if !store.lmLinkConfig.availableRemoteModels.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Chọn mô hình trên LM Link Server")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white.opacity(0.6))

                                ForEach(store.lmLinkConfig.availableRemoteModels, id: \.self) { modelID in
                                    let isChosen = store.lmLinkConfig.selectedRemoteModel == modelID
                                    Button {
                                        store.lmLinkConfig.selectedRemoteModel = modelID
                                        viewModel.useLMLinkActive = true
                                    } label: {
                                        HStack {
                                            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                                                .foregroundColor(isChosen ? .green : .white.opacity(0.4))
                                            Text(modelID)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(.white)
                                            Spacer()
                                        }
                                        .padding(12)
                                        .background(Color.white.opacity(isChosen ? 0.12 : 0.05))
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(16)
                            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }

                        if viewModel.useLMLinkActive {
                            Button(role: .destructive) {
                                viewModel.useLMLinkActive = false
                                store.lmLinkConfig.isEnabled = false
                            } label: {
                                Text("Ngắt LM Link & Quay về chạy 100% Offline trên iPhone")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.orange)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.orange.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("LM Link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                        .foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Legal & Info Sheet

struct LegalInfoSheet: View {
    let title: String
    let content: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea()
                ScrollView {
                    Text(content)
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.85))
                        .lineSpacing(5)
                        .padding(20)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                        .foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
