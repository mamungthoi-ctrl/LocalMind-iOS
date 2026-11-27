import SwiftUI

struct ChatView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var store: ConversationStore
    @ObservedObject var modelManager: ModelManager

    @State private var showModelLibrary = false
    @State private var showSettings = false
    @State private var showHistory = false
    @FocusState private var isInputFocused: Bool

    private let quickPrompts = [
        "Giải thích ngắn gọn cách AI chạy offline trên iPhone",
        "Viết 1 đoạn SwiftUI tạo nút bấm bo tròn có hiệu ứng",
        "Lập kế hoạch học tập hiệu quả trong 7 ngày",
        "Dịch sang tiếng Anh: Hôm nay trời rất đẹp"
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                statusHeaderBar

                if let warning = viewModel.bannerWarning {
                    noticeBanner(text: warning, icon: "exclamationmark.triangle.fill", color: .orange) {
                        viewModel.bannerWarning = nil
                    }
                }

                if let error = viewModel.bannerError {
                    noticeBanner(text: error, icon: "xmark.octagon.fill", color: .red) {
                        viewModel.bannerError = nil
                    }
                }

                messagesArea

                if viewModel.isGenerating {
                    liveMetricsBar
                }

                inputBar
            }
            .background(Color(.systemBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showHistory = true
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .accessibilityLabel("Lịch sử chat")
                }

                ToolbarItem(placement: .principal) {
                    Button {
                        showModelLibrary = true
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(modelStatusColor)
                                .frame(width: 8, height: 8)
                            Text(modelStatusTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(Capsule())
                    }
                }

                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        viewModel.stopGeneration()
                        store.createNewConversation()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("Cuộc trò chuyện mới")

                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Cấu hình AI")
                }
            }
            .sheet(isPresented: $showModelLibrary) {
                ModelLibraryView(viewModel: viewModel, modelManager: modelManager)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(viewModel: viewModel, store: store)
            }
            .sheet(isPresented: $showHistory) {
                ConversationListView(store: store)
            }
        }
    }

    // MARK: - Subviews

    private var statusHeaderBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Image(systemName: "memorychip")
                    .font(.caption2)
                Text("RAM trống: \(viewModel.memorySnapshot.formattedAvailable)")
                    .font(.caption2.monospacedDigit())
            }
            .foregroundColor(ramColor)

            Spacer()

            HStack(spacing: 6) {
                Label(store.settings.useMetalGPU ? "Metal GPU" : "CPU", systemImage: store.settings.useMetalGPU ? "bolt.fill" : "cpu")
                    .font(.caption2.weight(.medium))
                    .foregroundColor(store.settings.useMetalGPU ? .accentColor : .secondary)

                Text("•")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                Text("Ctx \(viewModel.liveContextCapacity)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)

                Text("•")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                Text(String(format: "T=%.1f", store.settings.temperature))
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground).opacity(0.65))
        .overlay(Divider(), alignment: .bottom)
    }

    private var messagesArea: some View {
        let messages = store.activeConversation?.messages ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                if messages.isEmpty {
                    emptyStateView
                        .padding(.horizontal, 20)
                        .padding(.top, 36)
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(messages) { message in
                            let isLast = message.id == messages.last?.id
                            MessageBubbleView(
                                message: message,
                                isStreamingThisMessage: isLast && viewModel.isGenerating && message.role == .assistant
                            )
                            .id(message.id)
                        }
                        Color.clear
                            .frame(height: 6)
                            .id("BOTTOM_ANCHOR")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                }
            }
            .onChange(of: messages.last?.content ?? "") { _ in
                if viewModel.isGenerating {
                    proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                }
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 72, height: 72)
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 32))
                    .foregroundColor(.accentColor)
            }

            VStack(spacing: 6) {
                Text("LocalMind AI")
                    .font(.title2.bold())
                Text("Chạy 100% offline trên iPhone bằng GGUF + Apple Metal.\nKhông cần internet, dữ liệu không rời khỏi máy.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            if viewModel.loadedModel == nil {
                Button {
                    showModelLibrary = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text(modelManager.localModels.isEmpty ? "Tải Model AI nhẹ đầu tiên (~400 MB)" : "Chọn Model GGUF để bắt đầu")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Gợi ý hỏi nhanh")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                        .padding(.leading, 4)

                    ForEach(quickPrompts, id: \.self) { prompt in
                        Button {
                            viewModel.sendMessage(overrideText: prompt)
                        } label: {
                            HStack {
                                Text(prompt)
                                    .font(.subheadline)
                                    .foregroundColor(.primary)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var liveMetricsBar: some View {
        HStack(spacing: 10) {
            ProgressView()
                .scaleEffect(0.75)

            Text(String(format: "%.1f tok/s", viewModel.liveTokensPerSecond))
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundColor(.orange)

            Text("• \(viewModel.liveTokenCount) tokens")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)

            Spacer()

            Text("Context \(viewModel.liveContextUsed)/\(viewModel.liveContextCapacity)")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(.secondarySystemBackground))
        .overlay(Divider(), alignment: .top)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Nhập tin nhắn cho AI offline...", text: $viewModel.inputText, axis: .vertical)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            if viewModel.isGenerating {
                Button {
                    viewModel.stopGeneration()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 34))
                        .foregroundColor(.red)
                }
                .accessibilityLabel("Dừng trả lời")
            } else {
                Button {
                    isInputFocused = false
                    viewModel.sendMessage()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 34))
                        .foregroundColor(canSend ? .accentColor : Color(.tertiaryLabel))
                }
                .disabled(!canSend)
                .accessibilityLabel("Gửi tin nhắn")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .overlay(Divider(), alignment: .top)
    }

    private func noticeBanner(text: String, icon: String, color: Color, onDismiss: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
                .padding(.top, 1)
            Text(text)
                .font(.caption)
                .foregroundColor(.primary)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(color.opacity(0.12))
    }

    // MARK: - Helpers

    private var canSend: Bool {
        !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.isLoadingModel
    }

    private var modelStatusTitle: String {
        if viewModel.isLoadingModel { return "Đang nạp model..." }
        if let loaded = viewModel.loadedModel { return loaded.name }
        return "Chọn Model AI"
    }

    private var modelStatusColor: Color {
        if viewModel.isLoadingModel { return .orange }
        if viewModel.loadedModel != nil { return .green }
        return .gray
    }

    private var ramColor: Color {
        switch viewModel.memorySnapshot.healthLevel {
        case .comfortable: return .green
        case .caution: return .orange
        case .critical: return .red
        }
    }
}
