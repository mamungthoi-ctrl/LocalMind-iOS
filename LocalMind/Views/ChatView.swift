import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct QuickSuggestionCardItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let prompt: String
    let isImageGen: Bool
}

struct ChatView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var store: ConversationStore
    @ObservedObject var modelManager: ModelManager

    // Navigation & Overlays
    @State private var showSidebarDrawer = false
    @State private var showModelPopover = false
    @State private var showPlusMenu = false
    @State private var showModelLibrary = false
    @State private var showSettings = false
    @State private var showLMLinkSheet = false
    @State private var showImageStudio = false

    // Media Pickers
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showCameraPicker = false
    @State private var showDocumentImporter = false

    @FocusState private var isInputFocused: Bool

    private let suggestionCards: [QuickSuggestionCardItem] = [
        QuickSuggestionCardItem(
            title: "Nâng cao",
            subtitle: "Năng suất của tôi",
            prompt: "Hãy gợi ý cho tôi 5 phương pháp thực tế nhất để tăng gấp đôi năng suất học tập và làm việc mỗi ngày.",
            isImageGen: false
        ),
        QuickSuggestionCardItem(
            title: "Kể cho tôi",
            subtitle: "Một điều thú vị",
            prompt: "Kể cho tôi một sự thật khoa học hoặc vũ trụ cực kỳ thú vị mà ít người biết đến.",
            isImageGen: false
        ),
        QuickSuggestionCardItem(
            title: "Tạo ảnh AI",
            subtitle: "Vẽ tranh nghệ thuật",
            prompt: "Phi hành gia đứng trên đỉnh núi sao Hỏa ngắm dải ngân hà rực rỡ ánh neon cyberpunk",
            isImageGen: true
        ),
        QuickSuggestionCardItem(
            title: "Viết lách",
            subtitle: "Chuyên nghiệp hơn",
            prompt: "Hãy giúp tôi viết một bức email chuyên nghiệp, lịch sự để đề xuất hợp tác dự án công nghệ.",
            isImageGen: false
        ),
        QuickSuggestionCardItem(
            title: "Nhận diện",
            subtitle: "Phân tích hình ảnh",
            prompt: "Hãy giải thích cách đính kèm ảnh để AI phân tích văn bản OCR và nhận diện vật thể offline trên iPhone.",
            isImageGen: false
        )
    ]

    var body: some View {
        ZStack(alignment: .leading) {
            // Main Chat Canvas
            mainChatCanvas
                .scaleEffect(showSidebarDrawer ? 0.96 : 1.0)
                .offset(x: showSidebarDrawer ? 290 : 0)
                .disabled(showSidebarDrawer)
                .animation(.spring(response: 0.32, dampingFraction: 0.86), value: showSidebarDrawer)

            // Dimmed backdrop when Left Drawer is open
            if showSidebarDrawer {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            showSidebarDrawer = false
                        }
                    }
                    .transition(.opacity)
            }

            // Slide-out Left Sidebar Drawer (matching video 00:06 - 00:08)
            if showSidebarDrawer {
                SidebarDrawerView(
                    store: store,
                    onSelectConversation: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            showSidebarDrawer = false
                        }
                    },
                    onOpenSettings: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            showSidebarDrawer = false
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            showSettings = true
                        }
                    },
                    onOpenImageStudio: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            showSidebarDrawer = false
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            showImageStudio = true
                        }
                    }
                )
                .frame(width: 290)
                .transition(.move(edge: .leading))
                .zIndex(10)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if store.settings.showKeyboardOnLaunch {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    isInputFocused = true
                }
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    await MainActor.run {
                        viewModel.attachImage(uiImage)
                    }
                }
                await MainActor.run {
                    selectedPhotoItem = nil
                }
            }
        }
        .fileImporter(
            isPresented: $showDocumentImporter,
            allowedContentTypes: [.pdf, .plainText, .json, .commaSeparatedText, .sourceCode, .data, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                viewModel.attachDocument(from: first)
            }
        }
        .sheet(isPresented: $showCameraPicker) {
            CameraCapturePicker { capturedImage in
                viewModel.attachImage(capturedImage)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showModelLibrary) {
            ModelLibraryView(viewModel: viewModel, modelManager: modelManager)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                viewModel: viewModel,
                store: store,
                modelManager: modelManager,
                onOpenModelManager: {
                    showSettings = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showModelLibrary = true
                    }
                },
                onOpenLMLink: {
                    showSettings = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showLMLinkSheet = true
                    }
                },
                onOpenImageStudio: {
                    showSettings = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showImageStudio = true
                    }
                }
            )
        }
        .sheet(isPresented: $showLMLinkSheet) {
            LMLinkSettingsSheet(viewModel: viewModel, store: store)
        }
        .sheet(isPresented: $showImageStudio) {
            ImageStudioView(viewModel: viewModel, imageGenerator: viewModel.imageGenerator)
        }
    }

    // MARK: - Main Chat Canvas

    private var mainChatCanvas: some View {
        ZStack {
            // Deep Atmospheric Violet-to-Obsidian Background Gradient (matching video 00:02)
            atmosphericBackground

            VStack(spacing: 0) {
                topNavigationBar

                // Optional Error / Warning Toast Banner (matching video 00:03 glass toast style)
                if let warning = viewModel.bannerWarning {
                    floatingStatusToast(
                        title: "Cảnh báo bộ nhớ",
                        subtitle: warning,
                        icon: "exclamationmark.triangle.fill",
                        tint: .orange
                    ) {
                        viewModel.bannerWarning = nil
                    }
                }

                if let error = viewModel.bannerError {
                    floatingStatusToast(
                        title: "Thông báo",
                        subtitle: error,
                        icon: "exclamationmark.triangle.fill",
                        tint: .yellow
                    ) {
                        viewModel.bannerError = nil
                    }
                }

                messagesOrHeroArea

                if viewModel.isGenerating || viewModel.imageGenerator.isGeneratingImage {
                    liveGenerationBar
                }

                // Bottom suggestion cards when conversation is empty
                if (store.activeConversation?.messages ?? []).isEmpty {
                    suggestionCardsStrip
                        .padding(.bottom, 10)
                }

                bottomInputBar
            }

            // Tap-away catcher for popovers
            if showModelPopover || showPlusMenu {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            showModelPopover = false
                            showPlusMenu = false
                        }
                    }
            }

            // Top Center Floating Glassmorphic Model Picker Popover (matching video 00:04)
            if showModelPopover {
                VStack {
                    quickModelPickerPopover
                        .padding(.top, 56)
                    Spacer()
                }
                .transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity))
                .zIndex(20)
            }

            // Bottom Left Floating '+' Glassmorphic Action Menu (matching video 00:34 - 00:37)
            if showPlusMenu {
                VStack {
                    Spacer()
                    HStack {
                        plusActionPopoverMenu
                            .padding(.leading, 16)
                            .padding(.bottom, 74)
                        Spacer()
                    }
                }
                .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
                .zIndex(20)
            }
        }
    }

    // MARK: - Atmospheric Background

    private var atmosphericBackground: some View {
        ZStack {
            Color(red: 0.03, green: 0.03, blue: 0.04)
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    Color(red: 0.38, green: 0.19, blue: 0.58).opacity(0.92),
                    Color(red: 0.25, green: 0.12, blue: 0.40).opacity(0.75),
                    Color(red: 0.09, green: 0.05, blue: 0.16).opacity(0.45),
                    Color(red: 0.02, green: 0.02, blue: 0.03)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color(red: 0.56, green: 0.30, blue: 0.86).opacity(0.35),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 380
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Top Navigation Bar (matching video 00:02)

    private var topNavigationBar: some View {
        HStack(spacing: 12) {
            // Left Circular Hamburger Button
            Button {
                isInputFocused = false
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    showModelPopover = false
                    showPlusMenu = false
                    showSidebarDrawer.toggle()
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                    )
            }

            Spacer()

            // Center Model Title Button ("Gemma 4 Mobile E2B >")
            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                    showPlusMenu = false
                    showModelPopover.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    if viewModel.isLoadingModel {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(.white)
                    }
                    Text(activeModelPrimaryTitle)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Text(activeModelParamBadge)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.62))

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.55))
                        .rotationEffect(.degrees(showModelPopover ? 90 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .buttonStyle(.plain)

            Spacer()

            // Right Circular New Chat Button
            Button {
                isInputFocused = false
                viewModel.stopGeneration()
                store.createNewConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    // MARK: - Top Center Quick Model Picker Popover (matching video 00:04)

    private var quickModelPickerPopover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Chọn mô hình")
                .font(.caption.weight(.semibold))
                .foregroundColor(.white.opacity(0.55))
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 6)

            if modelManager.localModels.isEmpty {
                // Show featured quick-install presets when no GGUF is downloaded yet
                ForEach(featuredQuickCatalogModels) { item in
                    Button {
                        showModelPopover = false
                        showModelLibrary = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.purple)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(item.name)")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(.white)
                                Text("Chưa tải • \(item.approxSizeMB) MB")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.55))
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    Divider().background(Color.white.opacity(0.12))
                }
            } else {
                ForEach(modelManager.localModels) { file in
                    let isSelected = !viewModel.useLMLinkActive && (viewModel.loadedModel?.url == file.url)
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            showModelPopover = false
                        }
                        viewModel.loadModel(file)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(isSelected ? .white : .clear)
                                .frame(width: 16)

                            Text("\(file.name) (\(file.paramTag))")
                                .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                                .foregroundColor(.white)
                                .lineLimit(2)

                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                    }
                    .buttonStyle(.plain)
                    Divider().background(Color.white.opacity(0.12))
                }
            }

            // LM Link Row (matching video 00:04)
            Button {
                showModelPopover = false
                if store.lmLinkConfig.isEnabled && viewModel.lmLinkConnected {
                    viewModel.useLMLinkActive.toggle()
                } else {
                    showLMLinkSheet = true
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            if viewModel.useLMLinkActive {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.green)
                            }
                            Text("LM Link")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        Text(viewModel.lmLinkConnected
                             ? "Đã kết nối • \(store.lmLinkConfig.selectedRemoteModel)"
                             : "Chưa kết nối - Bấm để nối PC / Ollama")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.5))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
            }
            .buttonStyle(.plain)

            Divider().background(Color.white.opacity(0.12))

            // Open Full Model Manager Row
            Button {
                showModelPopover = false
                showModelLibrary = true
            } label: {
                HStack {
                    Label("Quản lý & Tải thêm mô hình...", systemImage: "cube.transparent")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color(red: 0.78, green: 0.62, blue: 1.0))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.45))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
            }
            .buttonStyle(.plain)
        }
        .frame(width: 270)
        .background(.ultraThinMaterial)
        .background(Color(red: 0.14, green: 0.11, blue: 0.20).opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.45), radius: 24, x: 0, y: 12)
    }

    private var featuredQuickCatalogModels: [CatalogModel] {
        let all = CatalogModel.curatedCatalog
        let preferredIDs = ["bonsai-qwen3-1.7b", "gemma4-mobile-e2b", "lfm3-1.2b", "qwen3.5-2b"]
        return preferredIDs.compactMap { id in all.first { $0.id == id } }
    }

    // MARK: - Center Messages or Hero Area

    private var messagesOrHeroArea: some View {
        let messages = store.activeConversation?.messages ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                if messages.isEmpty {
                    heroSpotlightView
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 28)
                        .padding(.top, 110)
                        .padding(.bottom, 40)
                } else {
                    LazyVStack(spacing: 16) {
                        ForEach(messages) { message in
                            let isLast = message.id == messages.last?.id
                            MessageBubbleView(
                                message: message,
                                isStreamingThisMessage: isLast && viewModel.isGenerating && message.role == .assistant,
                                onRegenerateImage: { prompt in
                                    viewModel.generateImageInChat(prompt: prompt)
                                }
                            )
                            .id(message.id)
                        }
                        Color.clear
                            .frame(height: 8)
                            .id("BOTTOM_ANCHOR")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _ in
                withAnimation(.easeOut(duration: 0.22)) {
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

    // MARK: - Center Hero Spotlight (matching video 00:02 "认识 LFM 3" + "试试看")

    private var heroSpotlightView: some View {
        VStack(spacing: 16) {
            Text(heroTitle)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)

            Text(heroSubtitle)
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(Color.white.opacity(0.68))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 8)

            HStack(spacing: 12) {
                Button {
                    if viewModel.loadedModel == nil && !viewModel.useLMLinkActive {
                        if let first = modelManager.localModels.first {
                            viewModel.loadModel(first)
                        } else {
                            showModelLibrary = true
                        }
                    } else {
                        viewModel.sendMessage(
                            overrideText: "Xin chào! Hãy giới thiệu ngắn gọn các khả năng mạnh nhất của bạn (Suy luận sâu, Thị giác phân tích ảnh và Tạo ảnh AI)."
                        )
                    }
                } label: {
                    Text(viewModel.loadedModel == nil && modelManager.localModels.isEmpty ? "Tải mô hình ngay" : "Dùng thử ngay")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.22), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    showImageStudio = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Tạo ảnh AI")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(Color(red: 0.90, green: 0.78, blue: 1.0))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Color.purple.opacity(0.22))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.purple.opacity(0.45), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)

            // Subtle hardware status pill
            HStack(spacing: 8) {
                Circle()
                    .fill(ramDotColor)
                    .frame(width: 7, height: 7)
                Text("RAM khả dụng: \(viewModel.memorySnapshot.formattedAvailable)")
                Text("•")
                Text(store.settings.useMetalGPU ? "Apple Metal GPU" : "CPU")
                if store.settings.thinkingModeEnabled {
                    Text("•")
                    Label("Suy luận", systemImage: "lightbulb.fill")
                        .foregroundColor(.purple)
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.white.opacity(0.45))
            .padding(.top, 8)
        }
    }

    private var heroTitle: String {
        if viewModel.isImageGenMode {
            return "Phòng Tranh AI & Sáng Tạo"
        }
        if let loaded = viewModel.loadedModel {
            return "Khám phá \(loaded.familyName)"
        }
        return "Khám phá LFM 3 & Gemma 4"
    }

    private var heroSubtitle: String {
        if viewModel.isImageGenMode {
            return "Nhập mô tả bất kỳ để AI tự động vẽ tranh nghệ thuật độ phân giải cao hoặc kết xuất 100% offline bằng Apple Metal."
        }
        return "Chạy các mô hình AI mới nhất của Liquid AI, Google, PrismML & Qwen trực tiếp trên iPhone — hỗ trợ văn bản, hiểu hình ảnh, suy luận sâu và Tạo ảnh AI."
    }

    // MARK: - Horizontal 2-Line Suggestion Cards (matching video 00:02 & 00:38)

    private var suggestionCardsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(suggestionCards) { card in
                    Button {
                        if card.isImageGen {
                            viewModel.sendMessage(overrideText: card.prompt, forceImageGen: true)
                        } else {
                            viewModel.sendMessage(overrideText: card.prompt)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                if card.isImageGen {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.purple)
                                }
                                Text(card.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            Text(card.subtitle)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundColor(Color.white.opacity(0.55))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Live Generation Speed Bar

    private var liveGenerationBar: some View {
        HStack(spacing: 10) {
            ProgressView()
                .scaleEffect(0.75)
                .tint(.purple)

            if viewModel.imageGenerator.isGeneratingImage {
                Text(viewModel.imageGenerator.statusText.isEmpty ? "Đang vẽ ảnh AI..." : viewModel.imageGenerator.statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.purple)
                    .lineLimit(1)
            } else {
                Text(String(format: "%.1f tok/s", viewModel.liveTokensPerSecond))
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundColor(Color(red: 0.82, green: 0.62, blue: 1.0))

                Text("• \(viewModel.liveTokenCount) tokens")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.white.opacity(0.6))
            }

            Spacer()

            Text("Ctx \(viewModel.liveContextUsed)/\(viewModel.liveContextCapacity)")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.white.opacity(0.45))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Color(red: 0.09, green: 0.09, blue: 0.12))
    }

    // MARK: - Bottom Input Bar & Pending Attachments

    private var bottomInputBar: some View {
        VStack(spacing: 8) {
            // Active Mode / Pending Attachment Chips
            if !viewModel.pendingAttachments.isEmpty || viewModel.isAnalyzingAttachment || store.settings.thinkingModeEnabled || viewModel.isImageGenMode {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if store.settings.thinkingModeEnabled {
                            modeBadgeChip(
                                title: "Suy luận sâu",
                                icon: "lightbulb.fill",
                                color: Color(red: 0.68, green: 0.35, blue: 0.98)
                            ) {
                                viewModel.toggleThinkingMode()
                            }
                        }

                        if viewModel.isImageGenMode {
                            modeBadgeChip(
                                title: "Chế độ Tạo ảnh AI (\(viewModel.imageGenerator.selectedStyle.rawValue))",
                                icon: "wand.and.stars",
                                color: .pink
                            ) {
                                viewModel.isImageGenMode = false
                            }
                        }

                        if viewModel.isAnalyzingAttachment {
                            HStack(spacing: 6) {
                                ProgressView().scaleEffect(0.7)
                                Text("Đang quét Vision OCR...")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(.white.opacity(0.8))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Capsule())
                        }

                        ForEach(viewModel.pendingAttachments) { att in
                            pendingAttachmentChip(att)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            // Main Capsule Input Row (matching video 00:02 & 00:34)
            HStack(alignment: .bottom, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    // '+' Action Menu Trigger inside the dark capsule
                    Button {
                        isInputFocused = false
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                            showModelPopover = false
                            showPlusMenu.toggle()
                        }
                    } label: {
                        Image(systemName: showPlusMenu ? "xmark" : "plus")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(showPlusMenu ? 0.16 : 0.06))
                            .clipShape(Circle())
                    }

                    TextField(
                        viewModel.isImageGenMode ? "Mô tả bức ảnh bạn muốn AI vẽ..." : "Hỏi bất cứ điều gì...",
                        text: $viewModel.inputText,
                        axis: .vertical
                    )
                    .lineLimit(1...5)
                    .focused($isInputFocused)
                    .font(.system(size: 15))
                    .foregroundColor(.white)
                    .padding(.vertical, 8)

                    if viewModel.isGenerating {
                        Button {
                            viewModel.stopGeneration()
                        } label: {
                            Image(systemName: "stop.circle.fill")
                                .font(.system(size: 30))
                                .foregroundColor(.red)
                        }
                    } else if canSend {
                        Button {
                            isInputFocused = false
                            viewModel.sendMessage()
                        } label: {
                            Image(systemName: viewModel.isImageGenMode ? "wand.and.stars.inverse" : "arrow.up.circle.fill")
                                .font(.system(size: 30))
                                .foregroundColor(viewModel.isImageGenMode ? .pink : Color(red: 0.68, green: 0.42, blue: 1.0))
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(red: 0.11, green: 0.11, blue: 0.14))
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(
                            viewModel.isImageGenMode
                                ? Color.pink.opacity(0.55)
                                : Color.white.opacity(0.10),
                            lineWidth: 0.9
                        )
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
    }

    // MARK: - Floating '+' Action Menu (matching video 00:34 - 00:37 + Image Gen)

    private var plusActionPopoverMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            plusMenuRow(icon: "photo.on.rectangle", title: "Đính kèm ảnh") {
                showPlusMenu = false
                showPhotoPicker = true
            }

            plusMenuRow(icon: "camera", title: "Chụp ảnh") {
                showPlusMenu = false
                showCameraPicker = true
            }

            plusMenuRow(icon: "folder", title: "Đính kèm tệp") {
                showPlusMenu = false
                showDocumentImporter = true
            }

            Divider()
                .background(Color.white.opacity(0.14))
                .padding(.vertical, 4)

            plusMenuRow(
                icon: "lightbulb",
                title: store.settings.thinkingModeEnabled ? "Tắt suy luận sâu" : "Bật suy luận sâu",
                isActive: store.settings.thinkingModeEnabled,
                activeColor: Color(red: 0.75, green: 0.48, blue: 1.0)
            ) {
                viewModel.toggleThinkingMode()
                showPlusMenu = false
            }

            plusMenuRow(
                icon: "wand.and.stars",
                title: viewModel.isImageGenMode ? "Tắt chế độ Tạo ảnh" : "Tạo ảnh AI trong Chat",
                isActive: viewModel.isImageGenMode,
                activeColor: .pink
            ) {
                viewModel.isImageGenMode.toggle()
                showPlusMenu = false
            }

            plusMenuRow(
                icon: "paintbrush.pointed.fill",
                title: "Phòng tranh AI (Studio)",
                isActive: false,
                activeColor: .cyan
            ) {
                showPlusMenu = false
                showImageStudio = true
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .frame(width: 235)
        .background(.ultraThinMaterial)
        .background(Color(red: 0.12, green: 0.12, blue: 0.16).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.5), radius: 22, x: 0, y: 10)
    }

    private func plusMenuRow(
        icon: String,
        title: String,
        isActive: Bool = false,
        activeColor: Color = .purple,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isActive ? activeColor : .white.opacity(0.88))
                    .frame(width: 24)

                Text(title)
                    .font(.system(size: 15, weight: isActive ? .semibold : .regular))
                    .foregroundColor(isActive ? activeColor : .white)

                Spacer()

                if isActive {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(activeColor)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isActive ? activeColor.opacity(0.14) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helper Subviews

    private func floatingStatusToast(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.75))
                    .lineLimit(2)
            }

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .background(Color(red: 0.16, green: 0.13, blue: 0.22).opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 0.8)
        )
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func modeBadgeChip(title: String, icon: String, color: Color, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
            Text(title)
                .font(.system(size: 12, weight: .semibold))
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
            }
        }
        .foregroundColor(color)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(color.opacity(0.18))
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(color.opacity(0.45), lineWidth: 0.8)
        )
    }

    private func pendingAttachmentChip(_ att: MessageAttachment) -> some View {
        HStack(spacing: 8) {
            if att.kind == .image, let img = UIImage(contentsOfFile: att.fileURL.path) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "doc.text.fill")
                    .foregroundColor(.cyan)
            }

            Text(att.kind == .image ? "Ảnh đã quét Vision" : att.fileName)
                .font(.caption.weight(.medium))
                .foregroundColor(.white)
                .lineLimit(1)

            Button {
                viewModel.removePendingAttachment(att.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.12))
        .clipShape(Capsule())
    }

    // MARK: - Computed Properties

    private var canSend: Bool {
        (!viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !viewModel.pendingAttachments.isEmpty)
        && !viewModel.isLoadingModel
    }

    private var activeModelPrimaryTitle: String {
        if viewModel.isLoadingModel { return "Đang nạp..." }
        if viewModel.useLMLinkActive { return "LM Link" }
        if let loaded = viewModel.loadedModel { return loaded.name }
        return "Gemma 4 Mobile"
    }

    private var activeModelParamBadge: String {
        if viewModel.isLoadingModel { return "" }
        if viewModel.useLMLinkActive {
            let m = store.lmLinkConfig.selectedRemoteModel
            return m.isEmpty ? "LAN" : String(m.prefix(8))
        }
        if let loaded = viewModel.loadedModel { return loaded.paramTag }
        return "E2B"
    }

    private var ramDotColor: Color {
        switch viewModel.memorySnapshot.healthLevel {
        case .comfortable: return .green
        case .caution: return .orange
        case .critical: return .red
        }
    }
}

// MARK: - Camera UIImagePickerController Wrapper

struct CameraCapturePicker: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        } else {
            picker.sourceType = .photoLibrary
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraCapturePicker
        init(_ parent: CameraCapturePicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let img = info[.originalImage] as? UIImage {
                parent.onCapture(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
