import Foundation
import llama

enum LlamaEngineError: LocalizedError {
    case modelFileMissing
    case failedToLoadModel
    case failedToCreateContext
    case modelNotLoaded
    case promptTooLong(tokens: Int, maxContext: Int)
    case decodeFailed(code: Int32)

    var errorDescription: String? {
        switch self {
        case .modelFileMissing:
            return "Không tìm thấy tệp model .gguf trên máy."
        case .failedToLoadModel:
            return "Không thể nạp model GGUF. Tệp có thể bị lỗi hoặc vượt quá RAM khả dụng."
        case .failedToCreateContext:
            return "Không thể khởi tạo ngữ cảnh (KV Cache). Hãy thử giảm Context Length xuống 1024 hoặc 512."
        case .modelNotLoaded:
            return "Chưa có model AI nào được nạp. Hãy chọn hoặc tải một model GGUF trước."
        case .promptTooLong(let tokens, let maxContext):
            return "Tin nhắn quá dài (\(tokens) tokens) so với Context Length (\(maxContext)). Hãy tăng Context Length hoặc tạo đoạn chat mới."
        case .decodeFailed(let code):
            return "Lỗi xử lý token (mã \(code)). Hãy thử gửi lại hoặc tạo cuộc trò chuyện mới."
        }
    }
}

struct GenerationProgress: Sendable {
    let tokensGenerated: Int
    let tokensPerSecond: Double
    let contextUsed: Int
    let contextCapacity: Int
}

/// Thread-safe on-device GGUF inference engine built on llama.cpp with Metal GPU acceleration,
/// anti-repetition Min-P/Penalties sampler, Thinking (`<think>`) reasoning support, and Vision/File context injection.
actor LlamaEngine {
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var vocab: OpaquePointer?
    private var backendInitialized = false

    private(set) var loadedModelURL: URL?
    private(set) var loadedModelName: String?
    private(set) var loadedContextLength: Int = 2048
    private(set) var loadedGPULayers: Int = 99
    private(set) var isGenerating: Bool = false

    private var cancelRequested: Bool = false
    private let batchCapacity: Int32 = 256

    deinit {
        if let ctx = context {
            llama_free(ctx)
        }
        if let mdl = model {
            llama_model_free(mdl)
        }
    }

    var isModelLoaded: Bool {
        model != nil && context != nil && vocab != nil
    }

    func requestCancel() {
        cancelRequested = true
    }

    func unloadModel() {
        cancelRequested = true
        if let ctx = context {
            llama_free(ctx)
            context = nil
        }
        if let mdl = model {
            llama_model_free(mdl)
            model = nil
        }
        vocab = nil
        loadedModelURL = nil
        loadedModelName = nil
        isGenerating = false
    }

    /// Loads a GGUF file using mmap (low dirty RAM footprint) and initializes the llama_context.
    func loadModel(
        at url: URL,
        displayName: String,
        settings: GenerationSettings
    ) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LlamaEngineError.modelFileMissing
        }

        // Free any previously loaded model BEFORE allocating the new one (crucial on 4GB RAM!)
        unloadModel()

        if !backendInitialized {
            llama_backend_init()
            backendInitialized = true
        }

        var modelParams = llama_model_default_params()
        modelParams.use_mmap = true
        modelParams.use_mlock = false
        modelParams.n_gpu_layers = settings.useMetalGPU ? Int32(settings.gpuLayers) : 0

        let loadedModel: OpaquePointer? = url.path.withCString { cPath in
            llama_model_load_from_file(cPath, modelParams)
        }

        guard let validModel = loadedModel else {
            throw LlamaEngineError.failedToLoadModel
        }

        var ctxParams = llama_context_default_params()
        let safeCtx = max(256, min(settings.contextLength, 8192))
        ctxParams.n_ctx = UInt32(safeCtx)
        ctxParams.n_batch = UInt32(min(Int(batchCapacity), safeCtx))
        let threads = Int32(max(1, min(settings.cpuThreads, ProcessInfo.processInfo.processorCount)))
        ctxParams.n_threads = threads
        ctxParams.n_threads_batch = threads

        guard let validContext = llama_init_from_model(validModel, ctxParams) else {
            llama_model_free(validModel)
            throw LlamaEngineError.failedToCreateContext
        }

        guard let validVocab = llama_model_get_vocab(validModel) else {
            llama_free(validContext)
            llama_model_free(validModel)
            throw LlamaEngineError.failedToLoadModel
        }

        self.model = validModel
        self.context = validContext
        self.vocab = validVocab
        self.loadedModelURL = url
        self.loadedModelName = displayName
        self.loadedContextLength = Int(llama_n_ctx(validContext))
        self.loadedGPULayers = settings.useMetalGPU ? settings.gpuLayers : 0
    }

    /// Re-initializes only the context if contextLength / threads changed, without reloading weights from disk.
    func updateContextIfNeeded(settings: GenerationSettings) throws {
        guard let validModel = model else { return }
        let desiredGPULayers = settings.useMetalGPU ? settings.gpuLayers : 0
        if desiredGPULayers != loadedGPULayers, let url = loadedModelURL, let name = loadedModelName {
            try loadModel(at: url, displayName: name, settings: settings)
            return
        }

        let desiredCtx = max(256, min(settings.contextLength, 8192))
        if desiredCtx != loadedContextLength {
            if let oldCtx = context {
                llama_free(oldCtx)
                context = nil
            }
            var ctxParams = llama_context_default_params()
            ctxParams.n_ctx = UInt32(desiredCtx)
            ctxParams.n_batch = UInt32(min(Int(batchCapacity), desiredCtx))
            let threads = Int32(max(1, min(settings.cpuThreads, ProcessInfo.processInfo.processorCount)))
            ctxParams.n_threads = threads
            ctxParams.n_threads_batch = threads

            guard let newCtx = llama_init_from_model(validModel, ctxParams) else {
                throw LlamaEngineError.failedToCreateContext
            }
            context = newCtx
            loadedContextLength = Int(llama_n_ctx(newCtx))
        }
    }

    /// Streams tokens for the provided chat conversation history and returns detailed speed metrics.
    func generate(
        messages: [ChatMessage],
        settings: GenerationSettings,
        onChunk: @escaping @Sendable (String, GenerationProgress) async -> Void
    ) async throws -> GenerationMetrics {
        guard let validModel = model, let validContext = context, let validVocab = vocab else {
            throw LlamaEngineError.modelNotLoaded
        }

        isGenerating = true
        cancelRequested = false
        defer { isGenerating = false }

        // Clear KV cache cleanly for deterministic multi-turn prompt evaluation
        llama_kv_cache_clear(validContext)

        let nCtx = Int(llama_n_ctx(validContext))
        let reservedForGen = min(max(128, settings.maxOutputTokens / 2), nCtx / 2)
        let maxPromptTokens = max(64, nCtx - reservedForGen)

        let effectiveSystemPrompt = buildEffectiveSystemPrompt(settings: settings)

        // Trim older turns automatically so 4GB devices never overflow context
        let promptTokens = buildFittingPromptTokens(
            messages: messages,
            systemPrompt: effectiveSystemPrompt,
            thinkingEnabled: settings.thinkingModeEnabled,
            model: validModel,
            vocab: validVocab,
            maxPromptTokens: maxPromptTokens
        )

        guard !promptTokens.isEmpty else {
            throw LlamaEngineError.promptTooLong(tokens: 0, maxContext: nCtx)
        }
        guard promptTokens.count < nCtx else {
            throw LlamaEngineError.promptTooLong(tokens: promptTokens.count, maxContext: nCtx)
        }

        let overallStart = Date()

        // Allocate reusable batch
        let effectiveBatchSize = min(Int(batchCapacity), nCtx)
        var batch = llama_batch_init(Int32(effectiveBatchSize), 0, 1)
        defer { llama_batch_free(batch) }

        // 1. Prefill prompt tokens in safe chunks of `effectiveBatchSize`
        var cursor = 0
        while cursor < promptTokens.count {
            if cancelRequested || Task.isCancelled {
                break
            }
            let chunkEnd = min(cursor + effectiveBatchSize, promptTokens.count)
            let chunkCount = chunkEnd - cursor
            batch.n_tokens = Int32(chunkCount)

            for i in 0..<chunkCount {
                let globalIndex = cursor + i
                let isVeryLastPromptToken = (globalIndex == promptTokens.count - 1)
                setBatchEntry(
                    &batch,
                    index: i,
                    token: promptTokens[globalIndex],
                    pos: Int32(globalIndex),
                    computeLogits: isVeryLastPromptToken
                )
            }

            let rc = llama_decode(validContext, batch)
            if rc != 0 {
                throw LlamaEngineError.decodeFailed(code: rc)
            }
            cursor = chunkEnd
            await Task.yield()
        }

        if cancelRequested || Task.isCancelled {
            let elapsed = max(0.001, Date().timeIntervalSince(overallStart))
            return GenerationMetrics(
                tokensGenerated: 0,
                promptTokens: promptTokens.count,
                tokensPerSecond: 0,
                timeToFirstTokenSec: elapsed,
                totalDurationSec: elapsed,
                modelName: loadedModelName ?? "Local Model"
            )
        }

        // 2. Build enhanced sampler chain (Repeat Penalty + Min-P + Top-K + Top-P + Temperature)
        let chainParams = llama_sampler_chain_default_params()
        guard let sampler = llama_sampler_chain_init(chainParams) else {
            throw LlamaEngineError.decodeFailed(code: -1)
        }
        defer { llama_sampler_free(sampler) }

        let repeatPenalty = Float(max(1.0, min(1.5, settings.repeatPenalty)))
        if repeatPenalty > 1.01 {
            llama_sampler_chain_add(
                sampler,
                llama_sampler_init_penalties(64, repeatPenalty, 0.0, 0.05)
            )
        }

        if settings.temperature <= 0.01 {
            llama_sampler_chain_add(sampler, llama_sampler_init_greedy())
        } else {
            let minP = Float(max(0.01, min(0.5, settings.minP)))
            llama_sampler_chain_add(sampler, llama_sampler_init_min_p(minP, 1))
            llama_sampler_chain_add(sampler, llama_sampler_init_top_k(Int32(max(1, settings.topK))))
            llama_sampler_chain_add(sampler, llama_sampler_init_top_p(Float(min(1.0, max(0.05, settings.topP))), 1))
            llama_sampler_chain_add(sampler, llama_sampler_init_temp(Float(settings.temperature)))
            llama_sampler_chain_add(sampler, llama_sampler_init_dist(UInt32.random(in: 1...UInt32.max)))
        }

        // 3. Autoregressive generation loop
        let maxNewTokens = min(settings.maxOutputTokens, max(1, nCtx - promptTokens.count))
        var nCur = promptTokens.count
        var generatedTokens = 0
        var firstTokenDate: Date?
        var pendingUTF8Bytes: [UInt8] = []
        var pendingEmitText = ""
        var lastEmitTime = Date()

        for _ in 0..<maxNewTokens {
            if cancelRequested || Task.isCancelled {
                break
            }

            let newToken = llama_sampler_sample(sampler, validContext, batch.n_tokens - 1)
            llama_sampler_accept(sampler, newToken)

            if llama_vocab_is_eog(validVocab, newToken) {
                break
            }

            let now = Date()
            if firstTokenDate == nil {
                firstTokenDate = now
            }
            generatedTokens += 1

            let pieceBytes = tokenToBytes(vocab: validVocab, token: newToken)
            pendingUTF8Bytes.append(contentsOf: pieceBytes)

            if let decoded = drainValidUTF8(from: &pendingUTF8Bytes) {
                pendingEmitText.append(decoded)
            }

            // Stream smoothly (~35ms batching keeps SwiftUI layout crisp)
            if !pendingEmitText.isEmpty && (now.timeIntervalSince(lastEmitTime) >= 0.035 || generatedTokens <= 3) {
                let genElapsed = max(0.001, now.timeIntervalSince(firstTokenDate ?? overallStart))
                let tps = Double(generatedTokens) / genElapsed
                let progress = GenerationProgress(
                    tokensGenerated: generatedTokens,
                    tokensPerSecond: tps,
                    contextUsed: nCur + 1,
                    contextCapacity: nCtx
                )
                let textToEmit = pendingEmitText
                pendingEmitText = ""
                lastEmitTime = now
                await onChunk(textToEmit, progress)
            }

            // Prepare next single-token decode step
            batch.n_tokens = 1
            setBatchEntry(&batch, index: 0, token: newToken, pos: Int32(nCur), computeLogits: true)
            nCur += 1

            let rc = llama_decode(validContext, batch)
            if rc != 0 {
                break
            }

            if generatedTokens % 4 == 0 {
                await Task.yield()
            }
        }

        // Flush any remaining UTF-8 bytes or buffered text
        if !pendingUTF8Bytes.isEmpty {
            pendingEmitText.append(String(decoding: pendingUTF8Bytes, as: UTF8.self))
            pendingUTF8Bytes.removeAll()
        }

        let endDate = Date()
        let totalDuration = max(0.001, endDate.timeIntervalSince(overallStart))
        let ttft = (firstTokenDate ?? endDate).timeIntervalSince(overallStart)
        let genDuration = max(0.001, endDate.timeIntervalSince(firstTokenDate ?? overallStart))
        let finalTPS = generatedTokens > 0 ? Double(generatedTokens) / genDuration : 0

        if !pendingEmitText.isEmpty {
            let finalProgress = GenerationProgress(
                tokensGenerated: generatedTokens,
                tokensPerSecond: finalTPS,
                contextUsed: nCur,
                contextCapacity: nCtx
            )
            await onChunk(pendingEmitText, finalProgress)
        }

        return GenerationMetrics(
            tokensGenerated: generatedTokens,
            promptTokens: promptTokens.count,
            tokensPerSecond: finalTPS,
            timeToFirstTokenSec: max(0, ttft),
            totalDurationSec: totalDuration,
            modelName: loadedModelName ?? "Local Model"
        )
    }

    // MARK: - Prompt Templating & Tokenization

    private func buildEffectiveSystemPrompt(settings: GenerationSettings) -> String {
        var base = settings.customInstructionsEnabled
            ? settings.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            : GenerationSettings.defaultSystemPrompt

        if settings.thinkingModeEnabled {
            base += "\nKhi trả lời, hãy suy nghĩ và phân tích từng bước bên trong cặp thẻ <think>...</think> trước khi đưa ra câu trả lời chính thức cho người dùng."
        }
        return base
    }

    private func buildFittingPromptTokens(
        messages: [ChatMessage],
        systemPrompt: String,
        thinkingEnabled: Bool,
        model: OpaquePointer,
        vocab: OpaquePointer,
        maxPromptTokens: Int
    ) -> [llama_token] {
        // Keep only non-empty user/assistant turns (or turns with attachments)
        let history = messages.filter { msg in
            msg.role != .system && (!msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !msg.attachments.isEmpty)
        }

        var dropCount = 0
        while true {
            let slice = Array(history.dropFirst(dropCount))
            let formatted = formatChatPrompt(
                systemPrompt: systemPrompt,
                messages: slice,
                thinkingEnabled: thinkingEnabled,
                model: model
            )
            let tokens = tokenize(text: formatted, vocab: vocab, addSpecial: true)
            if tokens.count <= maxPromptTokens || slice.count <= 1 {
                if tokens.count > maxPromptTokens {
                    return Array(tokens.suffix(maxPromptTokens))
                }
                return tokens
            }
            dropCount += (slice.count > 2 ? 2 : 1)
        }
    }

    private func formatChatPrompt(
        systemPrompt: String,
        messages: [ChatMessage],
        thinkingEnabled: Bool,
        model: OpaquePointer
    ) -> String {
        var allMessages: [(role: String, content: String)] = []
        let trimmedSystem = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSystem.isEmpty {
            allMessages.append(("system", trimmedSystem))
        }

        for (index, msg) in messages.enumerated() {
            var fullContent = msg.content
            // Append offline Vision OCR/Scene or Document extraction from attachments
            for att in msg.attachments where !att.extractedContext.isEmpty {
                fullContent += "\n\n\(att.extractedContext)"
            }
            // Strip old <think> blocks from previous assistant turns so they don't bloat context
            if msg.role == .assistant {
                let parsed = msg.parsedThinkingAndAnswer
                if !parsed.answer.isEmpty {
                    fullContent = parsed.answer
                }
            }
            // For Qwen3 models, support native /think or /no_think control on the last user message
            if msg.role == .user && index == messages.count - 1 {
                let modelLower = (loadedModelName ?? "").lowercased()
                if modelLower.contains("qwen3") || modelLower.contains("qwen 3") {
                    let tag = thinkingEnabled ? " /think" : " /no_think"
                    if !fullContent.contains("/think") && !fullContent.contains("/no_think") {
                        fullContent += tag
                    }
                }
            }
            allMessages.append((msg.role.rawValue, fullContent))
        }

        // Try native llama.cpp GGUF chat template first
        if let tmplPtr = llama_model_chat_template(model, nil) {
            if let formatted = applyNativeTemplate(tmplPtr: tmplPtr, messages: allMessages) {
                return formatted
            }
        }

        // Fallback to ChatML format
        var fallback = ""
        for item in allMessages {
            fallback += "<|im_start|>\(item.role)\n\(item.content)<|im_end|>\n"
        }
        fallback += "<|im_start|>assistant\n"
        return fallback
    }

    private func applyNativeTemplate(
        tmplPtr: UnsafePointer<CChar>,
        messages: [(role: String, content: String)]
    ) -> String? {
        var cRoles: [UnsafeMutablePointer<CChar>?] = []
        var cContents: [UnsafeMutablePointer<CChar>?] = []
        var chatStructs: [llama_chat_message] = []

        defer {
            for ptr in cRoles { free(ptr) }
            for ptr in cContents { free(ptr) }
        }

        for msg in messages {
            let roleDup = strdup(msg.role)
            let contentDup = strdup(msg.content)
            cRoles.append(roleDup)
            cContents.append(contentDup)
            chatStructs.append(
                llama_chat_message(
                    role: UnsafePointer(roleDup),
                    content: UnsafePointer(contentDup)
                )
            )
        }

        var bufSize: Int32 = 4096
        var buffer = [CChar](repeating: 0, count: Int(bufSize))

        var required = chatStructs.withUnsafeBufferPointer { chatPtr in
            llama_chat_apply_template(
                tmplPtr,
                chatPtr.baseAddress,
                chatStructs.count,
                true,
                &buffer,
                bufSize
            )
        }

        if required < 0 {
            return nil
        }

        if required >= bufSize {
            bufSize = required + 64
            buffer = [CChar](repeating: 0, count: Int(bufSize))
            required = chatStructs.withUnsafeBufferPointer { chatPtr in
                llama_chat_apply_template(
                    tmplPtr,
                    chatPtr.baseAddress,
                    chatStructs.count,
                    true,
                    &buffer,
                    bufSize
                )
            }
            if required < 0 {
                return nil
            }
        }

        let validBytes = buffer.prefix(Int(required)).map { UInt8(bitPattern: $0) }
        return String(decoding: validBytes, as: UTF8.self)
    }

    private func tokenize(text: String, vocab: OpaquePointer, addSpecial: Bool) -> [llama_token] {
        let utf8Count = Int32(text.utf8.count)
        let initialCapacity = max(64, Int(utf8Count) + 16)
        var tokens = [llama_token](repeating: 0, count: initialCapacity)

        let nTokens = text.withCString { cStr in
            llama_tokenize(
                vocab,
                cStr,
                utf8Count,
                &tokens,
                Int32(tokens.count),
                addSpecial,
                true
            )
        }

        if nTokens < 0 {
            let needed = Int(-nTokens)
            tokens = [llama_token](repeating: 0, count: needed)
            let retry = text.withCString { cStr in
                llama_tokenize(
                    vocab,
                    cStr,
                    utf8Count,
                    &tokens,
                    Int32(needed),
                    addSpecial,
                    true
                )
            }
            return retry > 0 ? Array(tokens.prefix(Int(retry))) : []
        }

        return Array(tokens.prefix(Int(nTokens)))
    }

    private func tokenToBytes(vocab: OpaquePointer, token: llama_token) -> [UInt8] {
        var buffer = [CChar](repeating: 0, count: 64)
        var count = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)

        if count < 0 {
            let needed = Int(-count)
            buffer = [CChar](repeating: 0, count: needed)
            count = llama_token_to_piece(vocab, token, &buffer, Int32(needed), 0, false)
        }

        guard count > 0 else { return [] }
        return buffer.prefix(Int(count)).map { UInt8(bitPattern: $0) }
    }

    private func drainValidUTF8(from bytes: inout [UInt8]) -> String? {
        guard !bytes.isEmpty else { return nil }

        if let full = String(bytes: bytes, encoding: .utf8) {
            bytes.removeAll(keepingCapacity: true)
            return full
        }

        for trim in 1...min(3, bytes.count) {
            let splitIndex = bytes.count - trim
            if splitIndex > 0, let prefix = String(bytes: bytes[0..<splitIndex], encoding: .utf8) {
                bytes = Array(bytes[splitIndex...])
                return prefix
            }
        }

        if bytes.count >= 8 {
            let lossy = String(decoding: bytes, as: UTF8.self)
            bytes.removeAll(keepingCapacity: true)
            return lossy
        }

        return nil
    }

    private func setBatchEntry(
        _ batch: inout llama_batch,
        index: Int,
        token: llama_token,
        pos: llama_pos,
        computeLogits: Bool
    ) {
        batch.token[index] = token
        batch.pos[index] = pos
        batch.n_seq_id[index] = 1
        if let seqIdPtr = batch.seq_id[index] {
            seqIdPtr[0] = 0
        }
        batch.logits[index] = computeLogits ? 1 : 0
    }
}
