import Foundation
import Combine
import UIKit

/// Coordinates LlamaEngine, LMLinkService, VisionAnalyzerService, ImageGeneratorService,
/// ConversationStore, ModelManager, live token/s metrics, and iOS memory warnings.
@MainActor
final class ChatViewModel: ObservableObject {
    @Published var inputText: String = ""
    @Published var isLoadingModel: Bool = false
    @Published var isGenerating: Bool = false
    @Published var loadedModel: LocalModelFile?
    @Published var liveTokensPerSecond: Double = 0
    @Published var liveTokenCount: Int = 0
    @Published var liveContextUsed: Int = 0
    @Published var liveContextCapacity: Int = 2048
    @Published var memorySnapshot: MemorySnapshot = MemoryMonitor.currentSnapshot()
    @Published var bannerError: String?
    @Published var bannerWarning: String?

    // Multimodal Attachments & Modes
    @Published var pendingAttachments: [MessageAttachment] = []
    @Published var isAnalyzingAttachment: Bool = false
    @Published var isImageGenMode: Bool = false
    @Published var useLMLinkActive: Bool = false
    @Published var lmLinkConnected: Bool = false
    @Published var isTestingLMLink: Bool = false

    let engine = LlamaEngine()
    let store: ConversationStore
    let modelManager: ModelManager
    let imageGenerator = ImageGeneratorService()

    private var generationTask: Task<Void, Never>?
    private var memoryTimer: Timer?
    private var memoryWarningObserver: NSObjectProtocol?

    init(store: ConversationStore, modelManager: ModelManager) {
        self.store = store
        self.modelManager = modelManager
        self.liveContextCapacity = store.settings.contextLength

        startMemoryMonitor()
        observeSystemMemoryWarnings()

        // Auto-load the first installed local model on launch for seamless experience
        if let firstLocal = modelManager.localModels.first {
            loadModel(firstLocal)
        }
    }

    deinit {
        memoryTimer?.invalidate()
        if let obs = memoryWarningObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func refreshMemory() {
        memorySnapshot = MemoryMonitor.currentSnapshot()
    }

    // MARK: - Model Loading & Selection

    func loadModel(_ modelFile: LocalModelFile) {
        guard !isLoadingModel else { return }
        stopGeneration()
        useLMLinkActive = false
        bannerError = nil
        bannerWarning = MemoryMonitor.safetyAdvice(forFileBytes: modelFile.sizeBytes)

        isLoadingModel = true
        let settings = store.settings

        Task {
            do {
                try await engine.loadModel(at: modelFile.url, displayName: modelFile.name, settings: settings)
                let ctxCap = await engine.loadedContextLength
                await MainActor.run {
                    self.loadedModel = modelFile
                    self.liveContextCapacity = ctxCap
                    self.liveContextUsed = 0
                    self.isLoadingModel = false
                    self.refreshMemory()
                }
            } catch {
                await MainActor.run {
                    self.loadedModel = nil
                    self.isLoadingModel = false
                    self.bannerError = error.localizedDescription
                    self.refreshMemory()
                }
            }
        }
    }

    func unloadModel() {
        stopGeneration()
        Task {
            await engine.unloadModel()
            await MainActor.run {
                self.loadedModel = nil
                self.liveTokensPerSecond = 0
                self.liveTokenCount = 0
                self.liveContextUsed = 0
                self.refreshMemory()
            }
        }
    }

    func applyUpdatedSettings() {
        let settings = store.settings
        liveContextCapacity = settings.contextLength
        guard loadedModel != nil, !isGenerating else { return }

        isLoadingModel = true
        bannerError = nil
        Task {
            do {
                try await engine.updateContextIfNeeded(settings: settings)
                let ctxCap = await engine.loadedContextLength
                await MainActor.run {
                    self.liveContextCapacity = ctxCap
                    self.isLoadingModel = false
                    self.refreshMemory()
                }
            } catch {
                await MainActor.run {
                    self.isLoadingModel = false
                    self.bannerError = error.localizedDescription
                    self.refreshMemory()
                }
            }
        }
    }

    // MARK: - LM Link Connection

    func testAndConnectLMLink() {
        guard !isTestingLMLink else { return }
        isTestingLMLink = true
        bannerError = nil
        let cfg = store.lmLinkConfig

        Task {
            do {
                let models = try await LMLinkService.shared.fetchAvailableModels(config: cfg)
                await MainActor.run {
                    self.store.lmLinkConfig.availableRemoteModels = models
                    if self.store.lmLinkConfig.selectedRemoteModel.isEmpty, let first = models.first {
                        self.store.lmLinkConfig.selectedRemoteModel = first
                    }
                    self.store.lmLinkConfig.isEnabled = true
                    self.lmLinkConnected = true
                    self.useLMLinkActive = true
                    self.isTestingLMLink = false
                }
            } catch {
                await MainActor.run {
                    self.lmLinkConnected = false
                    self.isTestingLMLink = false
                    self.bannerError = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Attachments (Vision Photos & Documents)

    func attachImage(_ image: UIImage) {
        isAnalyzingAttachment = true
        bannerError = nil
        Task {
            do {
                let attachment = try await VisionAnalyzerService.saveAndAnalyzeImage(image)
                await MainActor.run {
                    self.pendingAttachments.append(attachment)
                    self.isAnalyzingAttachment = false
                }
            } catch {
                await MainActor.run {
                    self.bannerError = "Không thể đính kèm ảnh: \(error.localizedDescription)"
                    self.isAnalyzingAttachment = false
                }
            }
        }
    }

    func attachDocument(from url: URL) {
        isAnalyzingAttachment = true
        bannerError = nil
        Task {
            do {
                let attachment = try VisionAnalyzerService.importDocument(from: url)
                await MainActor.run {
                    self.pendingAttachments.append(attachment)
                    self.isAnalyzingAttachment = false
                }
            } catch {
                await MainActor.run {
                    self.bannerError = "Không thể đọc tệp đính kèm: \(error.localizedDescription)"
                    self.isAnalyzingAttachment = false
                }
            }
        }
    }

    func removePendingAttachment(_ id: UUID) {
        pendingAttachments.removeAll { $0.id == id }
    }

    func toggleThinkingMode() {
        store.settings.thinkingModeEnabled.toggle()
    }

    // MARK: - Send Message (Chat / Vision / Thinking / Image Generation)

    func sendMessage(overrideText: String? = nil, forceImageGen: Bool = false) {
        let raw = overrideText ?? inputText
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !pendingAttachments.isEmpty else { return }
        guard !isGenerating else { return }

        // Check if this is an Image Generation request (via mode toggle or natural language intent)
        let detectedImgPrompt = ImageGeneratorService.detectImagePrompt(from: trimmed)
        if forceImageGen || isImageGenMode || detectedImgPrompt != nil {
            let promptToDraw = detectedImgPrompt ?? (trimmed.isEmpty ? "Phong cảnh vũ trụ cyberpunk tuyệt đẹp" : trimmed)
            if overrideText == nil { inputText = "" }
            isImageGenMode = false
            generateImageInChat(prompt: promptToDraw)
            return
        }

        // Otherwise normal or multimodal LLM/VLM generation
        if !useLMLinkActive && loadedModel == nil {
            if let firstLocal = modelManager.localModels.first {
                loadModel(firstLocal)
            } else {
                bannerError = "Chưa có mô hình AI nào trên máy. Hãy bấm vào tên mô hình ở thanh trên cùng để tải (chỉ ~400 MB)."
                return
            }
        }

        bannerError = nil
        let attachmentsToSend = pendingAttachments
        pendingAttachments.removeAll()

        if overrideText == nil {
            inputText = ""
        }

        if store.activeConversation == nil {
            store.createNewConversation()
        }

        let defaultPromptForAttachment = attachmentsToSend.contains(where: { $0.kind == .image })
            ? "Hãy phân tích chi tiết bức ảnh này và trích xuất các thông tin quan trọng."
            : "Hãy tóm tắt và phân tích nội dung tệp đính kèm này."

        let userText = trimmed.isEmpty ? defaultPromptForAttachment : trimmed
        let userMsg = ChatMessage(
            role: .user,
            content: userText,
            attachments: attachmentsToSend,
            isThinkingEnabled: store.settings.thinkingModeEnabled
        )
        store.appendMessage(userMsg)

        let assistantMsg = ChatMessage(
            role: .assistant,
            content: "",
            isThinkingEnabled: store.settings.thinkingModeEnabled
        )
        let assistantID = assistantMsg.id
        store.appendMessage(assistantMsg)

        let historyForInference = (store.activeConversation?.messages ?? []).filter { $0.id != assistantID }
        let settings = store.settings
        let lmConfig = store.lmLinkConfig
        let shouldUseLMLink = useLMLinkActive && lmConfig.isEnabled

        isGenerating = true
        liveTokensPerSecond = 0
        liveTokenCount = 0
        UIApplication.shared.isIdleTimerDisabled = true

        generationTask = Task {
            var accumulated = ""
            do {
                let metrics: GenerationMetrics
                if shouldUseLMLink {
                    metrics = try await LMLinkService.shared.streamChat(
                        messages: historyForInference,
                        settings: settings,
                        config: lmConfig
                    ) { chunk, progress in
                        await MainActor.run {
                            accumulated.append(chunk)
                            self.liveTokenCount = progress.tokensGenerated
                            self.liveTokensPerSecond = progress.tokensPerSecond
                            self.liveContextUsed = progress.contextUsed
                            self.liveContextCapacity = progress.contextCapacity
                            self.store.updateMessage(id: assistantID, content: accumulated, persist: false)
                        }
                    }
                } else {
                    try await engine.updateContextIfNeeded(settings: settings)
                    metrics = try await engine.generate(
                        messages: historyForInference,
                        settings: settings
                    ) { chunk, progress in
                        await MainActor.run {
                            accumulated.append(chunk)
                            self.liveTokenCount = progress.tokensGenerated
                            self.liveTokensPerSecond = progress.tokensPerSecond
                            self.liveContextUsed = progress.contextUsed
                            self.liveContextCapacity = progress.contextCapacity
                            self.store.updateMessage(id: assistantID, content: accumulated, persist: false)
                        }
                    }
                }

                await MainActor.run {
                    let finalContent = accumulated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "(Không có phản hồi)"
                        : accumulated
                    self.store.updateMessage(id: assistantID, content: finalContent, metrics: metrics, persist: true)
                    self.liveTokensPerSecond = metrics.tokensPerSecond
                    self.liveTokenCount = metrics.tokensGenerated
                    self.isGenerating = false
                    UIApplication.shared.isIdleTimerDisabled = false
                    self.refreshMemory()
                }
            } catch {
                await MainActor.run {
                    let errorText = accumulated.isEmpty
                        ? "⚠️ \(error.localizedDescription)"
                        : accumulated + "\n\n⚠️ \(error.localizedDescription)"
                    self.store.updateMessage(id: assistantID, content: errorText, persist: true)
                    self.bannerError = error.localizedDescription
                    self.isGenerating = false
                    UIApplication.shared.isIdleTimerDisabled = false
                    self.refreshMemory()
                }
            }
        }
    }

    // MARK: - In-Chat AI Image Generation

    func generateImageInChat(
        prompt: String,
        style: ImageGenStyle? = nil,
        aspectRatio: ImageAspectRatio? = nil
    ) {
        guard !isGenerating else { return }
        bannerError = nil

        if store.activeConversation == nil {
            store.createNewConversation()
        }

        let userMsg = ChatMessage(
            role: .user,
            content: "🎨 Tạo ảnh AI: \(prompt)"
        )
        store.appendMessage(userMsg)

        let chosenStyle = style ?? imageGenerator.selectedStyle
        let chosenRatio = aspectRatio ?? imageGenerator.selectedAspectRatio

        let assistantMsg = ChatMessage(
            role: .assistant,
            content: "<think>\nĐang phân tích bố cục ánh sáng, màu sắc và kết xuất bức tranh theo phong cách \(chosenStyle.rawValue) (\(chosenRatio.rawValue))...\n</think>\nĐang vẽ tranh cho bạn..."
        )
        let assistantID = assistantMsg.id
        store.appendMessage(assistantMsg)

        isGenerating = true
        let startDate = Date()

        generationTask = Task {
            do {
                let result = try await imageGenerator.generateImage(
                    prompt: prompt,
                    style: chosenStyle,
                    aspectRatio: chosenRatio,
                    lmLinkConfig: store.lmLinkConfig
                )
                let duration = max(0.1, Date().timeIntervalSince(startDate))
                let metrics = GenerationMetrics(
                    tokensGenerated: 1,
                    promptTokens: prompt.count,
                    tokensPerSecond: 1.0 / duration,
                    timeToFirstTokenSec: duration,
                    totalDurationSec: duration,
                    modelName: result.item.engineUsed
                )
                let replyText = """
                <think>
                • Mô tả gốc: "\(prompt)"
                • Prompt nghệ thuật: "\(result.item.enhancedPrompt)"
                • Phong cách: \(result.item.style) • Tỷ lệ: \(result.item.aspectRatio) (\(result.item.width)×\(result.item.height))
                • Engine kết xuất: \(result.item.engineUsed)
                </think>
                Đã tạo xong bức ảnh **\(prompt)** theo phong cách **\(result.item.style)**! Bạn có thể bấm vào ảnh để xem toàn màn hình, lưu về Thư viện Ảnh hoặc chia sẻ.
                """
                await MainActor.run {
                    self.store.updateMessage(
                        id: assistantID,
                        content: replyText,
                        metrics: metrics,
                        attachments: [result.attachment],
                        persist: true
                    )
                    self.isGenerating = false
                }
            } catch {
                await MainActor.run {
                    self.store.updateMessage(
                        id: assistantID,
                        content: "⚠️ Không thể tạo ảnh: \(error.localizedDescription)",
                        persist: true
                    )
                    self.bannerError = error.localizedDescription
                    self.isGenerating = false
                }
            }
        }
    }

    func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
        Task {
            await engine.requestCancel()
        }
        isGenerating = false
        UIApplication.shared.isIdleTimerDisabled = false
        store.saveConversations()
    }

    private func startMemoryMonitor() {
        memoryTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshMemory()
            }
        }
    }

    private func observeSystemMemoryWarnings() {
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.refreshMemory()
                if self.isGenerating {
                    self.stopGeneration()
                    self.bannerWarning = "iOS cảnh báo thiếu RAM! Đã dừng trả lời để giữ an toàn. Hãy giảm Context Length hoặc chọn model nhẹ hơn."
                } else if self.loadedModel != nil {
                    self.unloadModel()
                    self.bannerWarning = "iOS cảnh báo thiếu RAM nên app đã tạm gỡ model khỏi RAM. Bạn có thể nạp lại bất cứ lúc nào."
                }
            }
        }
    }
}
