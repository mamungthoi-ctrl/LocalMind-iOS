import Foundation
import Combine
import UIKit

/// Coordinates LlamaEngine, ConversationStore, ModelManager, live token/s metrics, and iOS memory warnings.
@MainActor
final class ChatViewModel: ObservableObject {
    @Published var inputText: String = ""
    @Published var isLoadingModel: Bool = false
    @Published var isGenerating: Bool = false
    @Published var loadedModel: LocalModelFile?
    @Published var liveTokensPerSecond: Double = 0
    @Published var liveTokenCount: Int = 0
    @Published var liveContextUsed: Int = 0
    @Published var liveContextCapacity: Int = 1024
    @Published var memorySnapshot: MemorySnapshot = MemoryMonitor.currentSnapshot()
    @Published var bannerError: String?
    @Published var bannerWarning: String?

    let engine = LlamaEngine()
    let store: ConversationStore
    let modelManager: ModelManager

    private var generationTask: Task<Void, Never>?
    private var memoryTimer: Timer?
    private var memoryWarningObserver: NSObjectProtocol?

    init(store: ConversationStore, modelManager: ModelManager) {
        self.store = store
        self.modelManager = modelManager
        self.liveContextCapacity = store.settings.contextLength

        startMemoryMonitor()
        observeSystemMemoryWarnings()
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

    func loadModel(_ modelFile: LocalModelFile) {
        guard !isLoadingModel else { return }
        stopGeneration()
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

    func sendMessage(overrideText: String? = nil) {
        let raw = overrideText ?? inputText
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !isGenerating else { return }

        guard loadedModel != nil else {
            bannerError = "Chưa có model AI nào đang chạy. Hãy bấm vào thanh Model phía trên để tải và nạp một model GGUF."
            return
        }

        bannerError = nil
        if overrideText == nil {
            inputText = ""
        }

        if store.activeConversation == nil {
            store.createNewConversation()
        }

        let userMsg = ChatMessage(role: .user, content: trimmed)
        store.appendMessage(userMsg)

        let assistantMsg = ChatMessage(role: .assistant, content: "")
        let assistantID = assistantMsg.id
        store.appendMessage(assistantMsg)

        let historyForInference = (store.activeConversation?.messages ?? []).filter { $0.id != assistantID }
        let settings = store.settings

        isGenerating = true
        liveTokensPerSecond = 0
        liveTokenCount = 0
        UIApplication.shared.isIdleTimerDisabled = true

        generationTask = Task {
            var accumulated = ""
            do {
                // Ensure context / GPU settings match latest preferences
                try await engine.updateContextIfNeeded(settings: settings)

                let metrics = try await engine.generate(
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
                    self.bannerWarning = "iOS cảnh báo thiếu RAM! Đã dừng trả lời để tránh văng app. Hãy giảm Context Length hoặc dùng model nhẹ hơn."
                } else if self.loadedModel != nil {
                    self.unloadModel()
                    self.bannerWarning = "iOS cảnh báo thiếu RAM nên app đã tự gỡ model để giữ ổn định. Bạn có thể nạp lại khi cần."
                }
            }
        }
    }
}
