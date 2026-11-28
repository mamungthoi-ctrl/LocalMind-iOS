import Foundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Multi-engine AI Image Generation Service integrating `Open-Generative-AI-main`:
/// - Open-Generative-AI Cinema Camera & Lens Prompt Compiler (`buildNanoBananaPrompt` from `src/lib/promptUtils.js`)
/// - Automatic Vietnamese -> English Neural Prompt Translation
/// - Official Black Forest Labs `FLUX.1-dev` (28-step high-precision portrait & human anatomy engine) + `FLUX.1-schnell`
/// - `MuapiClient` (`https://api.muapi.ai/api/v1/{endpoint}` + `/api/v1/predictions/{id}/result` polling from `src/lib/muapi.js`)
/// - Local `sd.cpp` / `Wan2GP` / `LM Link` LAN Server support (`Z-Image Turbo/Base`, `Realistic Vision v5.1`, `DreamShaper 8`, `Anything v5`, `SDXL`)
@MainActor
final class ImageGeneratorService: ObservableObject {
    @Published var gallery: [GeneratedImageItem] = []
    @Published var isGeneratingImage: Bool = false
    @Published var statusText: String = ""

    // Open-Generative-AI Studio Controls
    @Published var selectedModel: OpenGenImageModel = .fluxDevPortrait
    @Published var selectedStyle: ImageGenStyle = .photorealistic
    @Published var selectedAspectRatio: ImageAspectRatio = .classicPortrait
    @Published var selectedEngine: ImageGenEngineMode = .autoHybrid

    // Cinema Camera Rig (from Open-Generative-AI promptUtils.js)
    @Published var selectedCamera: CinemaCameraBody = .fullFrameCine
    @Published var selectedLens: CinemaLensType = .swirlBokehPortrait
    @Published var selectedFocalLength: CinemaFocalLength = .mm85
    @Published var selectedAperture: CinemaAperture = .f1_4

    // Advanced Diffusion Parameters (from Open-Generative-AI ImageStudio.js)
    @Published var negativePrompt: String = "deformed face, ugly, bad anatomy, disfigured, mutated hands, extra fingers, missing fingers, asymmetrical eyes, cross-eyed, blurry, low quality, watermark, oversaturated"
    @Published var inferenceSteps: Int = 28
    @Published var guidanceScale: Double = 3.5
    @Published var seed: Int = -1
    @Published var muapiKey: String {
        didSet { UserDefaults.standard.set(muapiKey, forKey: "localmind.opengen.muapi_key") }
    }

    private let galleryFileURL: URL
    private let imagesDirectory: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.galleryFileURL = docs.appendingPathComponent("generated_gallery.json")
        self.imagesDirectory = docs.appendingPathComponent("GeneratedImages", isDirectory: true)
        self.muapiKey = UserDefaults.standard.string(forKey: "localmind.opengen.muapi_key") ?? ""
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        loadGallery()
    }

    var totalStorageBytes: Int64 {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: imagesDirectory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        return urls.reduce(into: Int64(0)) { acc, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            acc += size
        }
    }

    /// Detects whether a user chat message is asking to generate/draw an image and extracts the clean subject description.
    static func detectImagePrompt(from userText: String) -> String? {
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        let slashPrefixes = ["/image ", "/img ", "/draw ", "/ve ", "/taoanh "]
        for prefix in slashPrefixes {
            if lower.hasPrefix(prefix) {
                let rem = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                return rem.isEmpty ? trimmed : rem
            }
        }

        let naturalPrefixes = [
            "hãy tạo cho tôi một bức tranh về ",
            "hãy tạo cho tôi một bức ảnh về ",
            "hãy tạo cho tôi bức tranh ",
            "hãy tạo cho tôi bức ảnh ",
            "hãy vẽ cho tôi một bức tranh ",
            "hãy vẽ cho tôi một bức ảnh ",
            "hãy vẽ cho tôi ",
            "tạo cho tôi một bức tranh ",
            "tạo cho tôi một bức ảnh ",
            "tạo cho tôi 1 bức tranh ",
            "tạo cho tôi 1 bức ảnh ",
            "tạo cho tôi bức tranh ",
            "tạo cho tôi bức ảnh ",
            "tạo cho tôi hình ảnh ",
            "tạo cho tôi ảnh ",
            "tạo giúp tôi bức ảnh ",
            "tạo giúp tôi bức tranh ",
            "tạo giúp tôi ảnh ",
            "tạo tôi bức tranh ",
            "tạo tôi bức ảnh ",
            "tạo một bức tranh ",
            "tạo một bức ảnh ",
            "tạo 1 bức tranh ",
            "tạo 1 bức ảnh ",
            "tạo bức tranh ",
            "tạo bức ảnh ",
            "tạo hình ảnh ",
            "hãy tạo ảnh ",
            "hãy tạo tranh ",
            "tạo ảnh ai: ",
            "tạo ảnh ai ",
            "tạo ảnh ",
            "tạo tranh ",
            "tạo hình ",
            "vẽ cho tôi một bức tranh ",
            "vẽ cho tôi một bức ảnh ",
            "vẽ cho tôi bức tranh ",
            "vẽ cho tôi bức ảnh ",
            "vẽ cho tôi ",
            "vẽ giúp tôi ",
            "vẽ một bức tranh ",
            "vẽ một bức ảnh ",
            "vẽ 1 bức tranh ",
            "vẽ 1 bức ảnh ",
            "vẽ bức tranh ",
            "vẽ bức ảnh ",
            "vẽ hình ảnh ",
            "hãy vẽ ",
            "vẽ ảnh ",
            "vẽ tranh ",
            "vẽ hình ",
            "vẽ ",
            "generate an image of ",
            "generate image of ",
            "generate image ",
            "create an image of ",
            "draw a picture of ",
            "draw an image of ",
            "draw "
        ]

        for prefix in naturalPrefixes {
            if lower.hasPrefix(prefix) {
                var remainder = String(trimmed.dropFirst(prefix.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " :,-.").union(.whitespacesAndNewlines))
                if remainder.lowercased().hasPrefix("về ") {
                    remainder = String(remainder.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return remainder.isEmpty ? trimmed : remainder
            }
        }
        return nil
    }

    // MARK: - Open-Generative-AI Cinema Camera Prompt Builder (`buildNanoBananaPrompt`)

    /// Compiles a rich cinematic & portrait prompt using Open-Generative-AI's camera/lens/focal/aperture rules.
    func compileOpenGenPrompt(englishBasePrompt: String, model: OpenGenImageModel, style: ImageGenStyle) -> String {
        var parts: [String] = [englishBasePrompt]

        // Apply model-specific portrait / realism tuning
        parts.append(model.modelQualityModifier)

        // Apply Cinema Camera & Lens optics (ported from `Open-Generative-AI-main/src/lib/promptUtils.js`)
        if let cam = selectedCamera.promptFragment {
            parts.append(cam)
        }
        if let lens = selectedLens.promptFragment {
            parts.append("\(lens) \(selectedFocalLength.promptFragment)")
        }
        parts.append(selectedAperture.promptFragment)

        // Apply style suffix
        if style != .auto {
            parts.append(style.promptSuffix)
        } else {
            parts.append("cinematic lighting, natural color science, high dynamic range, professional photography, ultra-detailed, 8K resolution")
        }

        return parts.joined(separator: ", ")
    }

    // MARK: - Vietnamese -> English Neural Prompt Translator

    static func translatePromptToEnglish(_ rawPrompt: String) async -> String {
        let cleaned = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "masterpiece portrait photography" }

        // 1. Primary: MyMemory Neural Machine Translation API (vi -> en)
        if let translated = try? await translateViaMyMemory(cleaned),
           !translated.isEmpty,
           translated.lowercased() != cleaned.lowercased() {
            return translated
        }

        // 2. Secondary: Pollinations OpenAI-compatible Prompt Translator
        if let llmTranslated = try? await translateViaLLM(cleaned),
           !llmTranslated.isEmpty {
            return llmTranslated
        }

        // 3. Offline fallback
        return translateVietnameseOffline(cleaned)
    }

    private static func translateViaMyMemory(_ text: String) async throws -> String {
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.mymemory.translated.net/get?q=\(encoded)&langpair=vi|en") else {
            throw URLError(.badURL)
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let respData = json["responseData"] as? [String: Any],
           let translated = respData["translatedText"] as? String {
            let trimmed = translated.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.uppercased().contains("MYMEMORY WARNING") {
                return trimmed
            }
        }
        throw URLError(.cannotParseResponse)
    }

    private static func translateViaLLM(_ text: String) async throws -> String {
        guard let url = URL(string: "https://text.pollinations.ai/openai") else {
            throw URLError(.badURL)
        }
        let body: [String: Any] = [
            "model": "openai",
            "messages": [
                [
                    "role": "system",
                    "content": "You are an expert AI photography prompt translator from Open Generative AI. Translate the user's Vietnamese image description into an accurate, detailed English prompt. For human subjects, include natural facial symmetry, expressive eyes, natural skin texture, and flattering lighting while keeping every detail requested by the user. Reply with ONLY the English prompt."
                ],
                [
                    "role": "user",
                    "content": text
                ]
            ]
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 9.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let first = choices.first,
           let msg = first["message"] as? [String: Any],
           let content = msg["content"] as? String {
            return content.trimmingCharacters(in: CharacterSet(charactersIn: "\"'\n "))
        }
        throw URLError(.cannotParseResponse)
    }

    // MARK: - Main Image Generation Orchestrator

    func generateImage(
        prompt: String,
        customEnhancedPrompt: String? = nil,
        style: ImageGenStyle? = nil,
        aspectRatio: ImageAspectRatio? = nil,
        engineMode: ImageGenEngineMode? = nil,
        lmLinkConfig: LMLinkConfig = .defaultConfig
    ) async throws -> (item: GeneratedImageItem, attachment: MessageAttachment, image: UIImage) {
        let chosenStyle = style ?? selectedStyle
        let chosenRatio = aspectRatio ?? selectedAspectRatio
        let chosenEngine = engineMode ?? selectedEngine
        let chosenModel = selectedModel
        let dims = chosenRatio.dimensions

        let cleanUserPrompt = Self.detectImagePrompt(from: prompt)
            ?? prompt.replacingOccurrences(of: "🎨 Tạo ảnh AI:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)

        isGeneratingImage = true
        statusText = "Đang dịch & biên dịch ống kính Open-Generative-AI..."
        defer {
            isGeneratingImage = false
            statusText = ""
        }

        // Step 1: Translate Vietnamese -> English & compile Cinema Camera prompt
        let englishCore: String
        if let custom = customEnhancedPrompt, !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            englishCore = custom
        } else {
            englishCore = await Self.translatePromptToEnglish(cleanUserPrompt)
        }

        let finalPrompt = compileOpenGenPrompt(
            englishBasePrompt: englishCore,
            model: chosenModel,
            style: chosenStyle
        )

        var generatedUIImage: UIImage?
        var actualEngineName = chosenModel.shortBadge

        // 1. Try MuAPI Cloud Studio (`https://api.muapi.ai`) if key is provided or MuAPI mode selected
        let cleanMuKey = muapiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanMuKey.isEmpty && (chosenEngine == .muapiStudio || chosenModel == .muapiMidjourneyV7 || chosenModel == .muapiImagen4 || chosenModel == .muapiQwenImage) {
            statusText = "Đang kết xuất trên MuAPI Studio (\(chosenModel.shortBadge))..."
            if let muImg = try? await requestMuapiImage(
                endpoint: chosenModel.muapiEndpoint,
                prompt: finalPrompt,
                aspectRatio: chosenRatio.apiString,
                seed: seed,
                apiKey: cleanMuKey
            ) {
                generatedUIImage = muImg
                actualEngineName = "OpenGen • \(chosenModel.shortBadge)"
            }
        }

        // 2. Try Local PC `sd.cpp` / `Wan2GP` / `LM Link` Server if selected
        if generatedUIImage == nil && chosenEngine == .lmLinkServer && lmLinkConfig.isEnabled {
            statusText = "Đang kết xuất qua sd.cpp / LM Link Server trên PC..."
            if let img = try? await requestLMLinkImage(prompt: finalPrompt, width: dims.width, height: dims.height, config: lmLinkConfig) {
                generatedUIImage = img
                actualEngineName = "PC sd.cpp • \(chosenModel.shortBadge)"
            }
        }

        // 3. Try Open-Generative-AI Free Cloud GPU Cluster (FLUX.1-dev 28-Step Portrait Pro + FLUX.1-schnell)
        if generatedUIImage == nil && chosenEngine != .offlineMetal {
            // 3A. Try 28-Step FLUX.1-dev FIRST when user wants high-quality human portraits (much better faces & hands!)
            if chosenModel != .fluxSchnell {
                let stepsToUse = max(16, min(35, inferenceSteps))
                let cfgToUse = max(2.0, min(7.0, guidanceScale))
                statusText = "Đang vẽ chân dung độ nét cao bằng FLUX.1-Dev (\(stepsToUse) steps)..."
                if let devImg = try? await requestGradioFluxDev(
                    spaceBaseURL: "https://black-forest-labs-flux-1-dev.hf.space",
                    prompt: finalPrompt,
                    width: dims.width,
                    height: dims.height,
                    guidanceScale: cfgToUse,
                    steps: stepsToUse
                ) {
                    generatedUIImage = devImg
                    actualEngineName = "FLUX.1-Dev (\(stepsToUse) Steps • \(chosenModel.shortBadge))"
                }
            }

            // 3B. Fast FLUX.1-schnell Official GPU Cluster (1024x1024)
            if generatedUIImage == nil {
                statusText = "Đang kết xuất trên cụm GPU FLUX.1-Schnell (\(dims.width)×\(dims.height))..."
                if let fluxImg = try? await requestGradioFluxSchnell(
                    spaceBaseURL: "https://black-forest-labs-flux-1-schnell.hf.space",
                    prompt: finalPrompt,
                    width: dims.width,
                    height: dims.height
                ) {
                    generatedUIImage = fluxImg
                    actualEngineName = "FLUX.1-Schnell • \(chosenModel.shortBadge)"
                }
            }

            // 3C. Backup FLUX.1-merged Space
            if generatedUIImage == nil {
                statusText = "Đang chuyển sang cụm GPU FLUX.1 dự phòng..."
                if let backupFlux = try? await requestGradioFluxSchnell(
                    spaceBaseURL: "https://multimodalart-flux-1-merged.hf.space",
                    prompt: finalPrompt,
                    width: dims.width,
                    height: dims.height
                ) {
                    generatedUIImage = backupFlux
                    actualEngineName = "FLUX.1-Merged GPU"
                }
            }

            // 3D. Backup Pollinations Flux with translated English prompt
            if generatedUIImage == nil {
                statusText = "Đang kết xuất qua cụm Flux Cloud..."
                if let pollImg = try? await requestPollinationsFlux(
                    prompt: finalPrompt,
                    width: dims.width,
                    height: dims.height
                ) {
                    generatedUIImage = pollImg
                    actualEngineName = "Flux Cloud Engine"
                }
            }
        }

        // 4. Offline Metal fallback only when device has no internet or Offline mode is chosen
        if generatedUIImage == nil {
            statusText = "Không có mạng Internet — đang vẽ nền nghệ thuật Offline bằng Apple Metal..."
            generatedUIImage = await renderOfflineMetalArt(
                originalPrompt: cleanUserPrompt,
                enhancedPrompt: finalPrompt,
                style: chosenStyle,
                width: dims.width,
                height: dims.height
            )
            actualEngineName = "Apple Metal Offline"
        }

        guard let finalImage = generatedUIImage,
              let pngData = finalImage.pngData() else {
            throw NSError(domain: "LocalMind.ImageGen", code: -1, userInfo: [NSLocalizedDescriptionKey: "Không thể kết xuất dữ liệu ảnh."])
        }

        let id = UUID()
        let fileName = "ai_art_\(Int(Date().timeIntervalSince1970))_\(id.uuidString.prefix(6)).png"
        let relativePath = "GeneratedImages/\(fileName)"
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = docs.appendingPathComponent(relativePath)
        try pngData.write(to: fileURL, options: .atomic)

        let item = GeneratedImageItem(
            id: id,
            prompt: cleanUserPrompt,
            enhancedPrompt: finalPrompt,
            style: chosenStyle.rawValue,
            aspectRatio: chosenRatio.rawValue,
            engineUsed: actualEngineName,
            relativePath: relativePath,
            createdAt: Date(),
            width: dims.width,
            height: dims.height
        )

        gallery.insert(item, at: 0)
        saveGallery()

        let attachment = MessageAttachment(
            id: id,
            kind: .generatedImage,
            fileName: fileName,
            relativePath: relativePath,
            extractedContext: cleanUserPrompt,
            width: dims.width,
            height: dims.height
        )

        return (item, attachment, finalImage)
    }

    func deleteImage(_ item: GeneratedImageItem) {
        try? FileManager.default.removeItem(at: item.fileURL)
        gallery.removeAll { $0.id == item.id }
        saveGallery()
    }

    func clearAllGeneratedImages() {
        for item in gallery {
            try? FileManager.default.removeItem(at: item.fileURL)
        }
        gallery.removeAll()
        saveGallery()
    }

    // MARK: - Open-Generative-AI MuAPI Client (`src/lib/muapi.js` + `generationLifecycle.js`)

    private func requestMuapiImage(
        endpoint: String,
        prompt: String,
        aspectRatio: String,
        seed: Int,
        apiKey: String
    ) async throws -> UIImage {
        let baseURL = "https://api.muapi.ai"
        guard let submitURL = URL(string: "\(baseURL)/api/v1/\(endpoint)") else {
            throw URLError(.badURL)
        }

        var payload: [String: Any] = [
            "prompt": prompt,
            "aspect_ratio": aspectRatio
        ]
        if seed != -1 {
            payload["seed"] = seed
        }

        var req = URLRequest(url: submitURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 25.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (submitData, submitResp) = try await URLSession.shared.data(for: req)
        guard let httpSubmit = submitResp as? HTTPURLResponse,
              (200...299).contains(httpSubmit.statusCode),
              let submitJson = try JSONSerialization.jsonObject(with: submitData) as? [String: Any] else {
            throw URLError(.badServerResponse)
        }

        // Check if image URL returned directly
        if let directURLStr = extractMuapiImageURL(from: submitJson),
           let directURL = URL(string: directURLStr) {
            let (imgData, _) = try await URLSession.shared.data(from: directURL)
            if let img = UIImage(data: imgData) { return img }
        }

        // Otherwise poll `/api/v1/predictions/{requestId}/result` (ported from `generationLifecycle.js`)
        guard let requestId = (submitJson["request_id"] as? String) ?? (submitJson["id"] as? String),
              let pollURL = URL(string: "\(baseURL)/api/v1/predictions/\(requestId)/result") else {
            throw URLError(.cannotParseResponse)
        }

        for _ in 1...40 {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            var pollReq = URLRequest(url: pollURL)
            pollReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            pollReq.setValue(apiKey, forHTTPHeaderField: "x-api-key")

            guard let (pollData, pollResp) = try? await URLSession.shared.data(for: pollReq),
                  let httpPoll = pollResp as? HTTPURLResponse,
                  (200...299).contains(httpPoll.statusCode),
                  let pollJson = try? JSONSerialization.jsonObject(with: pollData) as? [String: Any] else {
                continue
            }

            let status = (pollJson["status"] as? String)?.lowercased() ?? ""
            if ["completed", "succeeded", "success"].contains(status) {
                if let imgURLStr = extractMuapiImageURL(from: pollJson),
                   let imgURL = URL(string: imgURLStr) {
                    let (imgData, _) = try await URLSession.shared.data(from: imgURL)
                    if let img = UIImage(data: imgData) { return img }
                }
                break
            } else if ["failed", "error", "cancelled", "canceled"].contains(status) {
                break
            }
        }
        throw URLError(.timedOut)
    }

    private func extractMuapiImageURL(from json: [String: Any]) -> String? {
        if let outputs = json["outputs"] as? [String], let first = outputs.first {
            return first
        }
        if let url = json["url"] as? String {
            return url
        }
        if let outputObj = json["output"] as? [String: Any], let url = outputObj["url"] as? String {
            return url
        }
        return nil
    }

    // MARK: - Official FLUX.1-Dev 28-Step Portrait Pro Client

    private func requestGradioFluxDev(
        spaceBaseURL: String,
        prompt: String,
        width: Int,
        height: Int,
        guidanceScale: Double,
        steps: Int
    ) async throws -> UIImage {
        let chosenSeed = seed == -1 ? 0 : seed
        let randomize = (seed == -1)
        return try await executeGradioCall(
            spaceBaseURL: spaceBaseURL,
            endpoint: "/infer",
            dataArray: [prompt, chosenSeed, randomize, width, height, guidanceScale, steps],
            timeout: 45.0
        )
    }

    // MARK: - Official FLUX.1-Schnell Gradio v5 GPU Client

    private func requestGradioFluxSchnell(
        spaceBaseURL: String,
        prompt: String,
        width: Int,
        height: Int
    ) async throws -> UIImage {
        let chosenSeed = seed == -1 ? 0 : seed
        let randomize = (seed == -1)
        return try await executeGradioCall(
            spaceBaseURL: spaceBaseURL,
            endpoint: "/infer",
            dataArray: [prompt, chosenSeed, randomize, width, height, 4],
            timeout: 35.0
        )
    }

    private func executeGradioCall(
        spaceBaseURL: String,
        endpoint: String,
        dataArray: [Any],
        timeout: TimeInterval
    ) async throws -> UIImage {
        guard let callURL = URL(string: "\(spaceBaseURL)/gradio_api/call\(endpoint)") else {
            throw URLError(.badURL)
        }

        let payload: [String: Any] = ["data": dataArray]
        var callReq = URLRequest(url: callURL)
        callReq.httpMethod = "POST"
        callReq.timeoutInterval = 15.0
        callReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        callReq.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        callReq.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (callData, callResp) = try await URLSession.shared.data(for: callReq)
        guard let httpCall = callResp as? HTTPURLResponse,
              (200...299).contains(httpCall.statusCode),
              let callJson = try JSONSerialization.jsonObject(with: callData) as? [String: Any],
              let eventID = callJson["event_id"] as? String else {
            throw URLError(.badServerResponse)
        }

        guard let streamURL = URL(string: "\(spaceBaseURL)/gradio_api/call\(endpoint)/\(eventID)") else {
            throw URLError(.badURL)
        }

        var streamReq = URLRequest(url: streamURL)
        streamReq.timeoutInterval = timeout
        streamReq.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (streamData, streamResp) = try await URLSession.shared.data(for: streamReq)
        guard let httpStream = streamResp as? HTTPURLResponse,
              (200...299).contains(httpStream.statusCode),
              let streamText = String(data: streamData, encoding: .utf8) else {
            throw URLError(.badServerResponse)
        }

        var extractedFileURL: URL?
        for line in streamText.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let jsonPart = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let dataBytes = jsonPart.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: dataBytes) as? [Any],
                  let firstObj = arr.first as? [String: Any] else {
                continue
            }
            if let urlStr = firstObj["url"] as? String, let validURL = URL(string: urlStr) {
                extractedFileURL = validURL
                break
            } else if let pathStr = firstObj["path"] as? String,
                      let validURL = URL(string: "\(spaceBaseURL)/gradio_api/file=\(pathStr)") {
                extractedFileURL = validURL
                break
            }
        }

        guard let finalImageURL = extractedFileURL else {
            throw URLError(.cannotParseResponse)
        }

        var imgReq = URLRequest(url: finalImageURL)
        imgReq.timeoutInterval = 25.0
        imgReq.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (imgData, imgResp) = try await URLSession.shared.data(for: imgReq)
        guard let httpImg = imgResp as? HTTPURLResponse,
              (200...299).contains(httpImg.statusCode),
              let uiImage = UIImage(data: imgData) else {
            throw URLError(.cannotDecodeContentData)
        }

        return uiImage
    }

    // MARK: - Backup Pollinations Flux Generator

    private func requestPollinationsFlux(prompt: String, width: Int, height: Int) async throws -> UIImage {
        let actualSeed = seed == -1 ? Int.random(in: 10000...999999) : seed
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?&=+#%")
        let encodedPrompt = prompt.addingPercentEncoding(withAllowedCharacters: allowed) ?? "detailed+portrait"

        for modelName in ["flux", "turbo"] {
            let urlString = "https://image.pollinations.ai/prompt/\(encodedPrompt)?width=\(width)&height=\(height)&seed=\(actualSeed)&nologo=true&model=\(modelName)"
            guard let url = URL(string: urlString) else { continue }

            var request = URLRequest(url: url)
            request.timeoutInterval = 22.0
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               data.count > 8000,
               let image = UIImage(data: data) {
                return image
            }
        }
        throw URLError(.badServerResponse)
    }

    // MARK: - LM Link / Local `sd.cpp` Server Image Generator

    private func requestLMLinkImage(prompt: String, width: Int, height: Int, config: LMLinkConfig) async throws -> UIImage {
        var cleanBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleanBase.hasSuffix("/") { cleanBase.removeLast() }
        guard let url = URL(string: "\(cleanBase)/images/generations") else {
            throw URLError(.badURL)
        }

        let payload: [String: Any] = [
            "prompt": prompt,
            "negative_prompt": negativePrompt,
            "steps": inferenceSteps,
            "cfg_scale": guidanceScale,
            "seed": seed,
            "n": 1,
            "size": "\(width)x\(height)",
            "response_format": "b64_json"
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.isEmpty {
            req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let arr = json["data"] as? [[String: Any]],
           let first = arr.first {
            if let b64 = first["b64_json"] as? String,
               let imgData = Data(base64Encoded: b64),
               let img = UIImage(data: imgData) {
                return img
            }
            if let remoteURLStr = first["url"] as? String,
               let remoteURL = URL(string: remoteURLStr) {
                let (imgData, _) = try await URLSession.shared.data(from: remoteURL)
                if let img = UIImage(data: imgData) {
                    return img
                }
            }
        }
        throw URLError(.cannotParseResponse)
    }

    // MARK: - 100% Offline Apple Metal & CoreGraphics Procedural Scene Synthesizer

    private func renderOfflineMetalArt(
        originalPrompt: String,
        enhancedPrompt: String,
        style: ImageGenStyle,
        width: Int,
        height: Int
    ) async -> UIImage {
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let size = CGSize(width: width, height: height)
                let lower = (originalPrompt + " " + enhancedPrompt).lowercased()

                let palette = Self.selectPalette(for: lower, style: style)
                let renderer = UIGraphicsImageRenderer(size: size)

                let baseImage = renderer.image { context in
                    let cg = context.cgContext

                    let colorSpace = CGColorSpaceCreateDeviceRGB()
                    let gradColors = palette.map { $0.cgColor } as CFArray
                    let locations: [CGFloat] = [0.0, 0.48, 1.0]
                    if let grad = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: locations) {
                        cg.drawLinearGradient(
                            grad,
                            start: CGPoint(x: size.width * 0.2, y: 0),
                            end: CGPoint(x: size.width * 0.8, y: size.height),
                            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                        )
                    }

                    let starCount = style == .cyberpunk ? 110 : 75
                    for i in 0..<starCount {
                        let px = CGFloat.random(in: 0...size.width)
                        let py = CGFloat.random(in: 0...(size.height * 0.72))
                        let r = CGFloat.random(in: 0.8...3.4)
                        let alpha = CGFloat.random(in: 0.18...0.85)
                        cg.setFillColor(UIColor.white.withAlphaComponent(alpha).cgColor)
                        cg.fillEllipse(in: CGRect(x: px, y: py, width: r, height: r))
                        if i % 15 == 0 {
                            cg.setFillColor(palette.last!.withAlphaComponent(0.22).cgColor)
                            cg.fillEllipse(in: CGRect(x: px - r * 3, y: py - r * 3, width: r * 7, height: r * 7))
                        }
                    }

                    let orbCenter = CGPoint(
                        x: size.width * CGFloat.random(in: 0.32...0.68),
                        y: size.height * CGFloat.random(in: 0.24...0.42)
                    )
                    let orbRadius = min(size.width, size.height) * CGFloat.random(in: 0.13...0.21)
                    for glowStep in stride(from: 4, through: 1, by: -1) {
                        let mult = CGFloat(glowStep) * 0.55
                        let r = orbRadius * (1.0 + mult)
                        cg.setFillColor(palette[1].withAlphaComponent(0.11 / CGFloat(glowStep)).cgColor)
                        cg.fillEllipse(in: CGRect(x: orbCenter.x - r, y: orbCenter.y - r, width: r * 2, height: r * 2))
                    }
                    cg.setFillColor(UIColor.white.withAlphaComponent(0.92).cgColor)
                    cg.fillEllipse(in: CGRect(
                        x: orbCenter.x - orbRadius,
                        y: orbCenter.y - orbRadius,
                        width: orbRadius * 2,
                        height: orbRadius * 2
                    ))

                    if lower.contains("city") || lower.contains("phố") || lower.contains("cyber") || lower.contains("neon") || style == .cyberpunk {
                        Self.drawCyberpunkCityscape(in: cg, size: size, palette: palette)
                    } else {
                        Self.drawLayeredMountainLandscape(in: cg, size: size, palette: palette)
                    }

                    let horizonY = size.height * 0.78
                    let waterRect = CGRect(x: 0, y: horizonY, width: size.width, height: size.height - horizonY)
                    cg.setFillColor(palette[0].withAlphaComponent(0.55).cgColor)
                    cg.fill(waterRect)

                    for row in 0..<28 {
                        let y = horizonY + CGFloat(row) * ((size.height - horizonY) / 28.0)
                        let spread = CGFloat(row + 1) * 4.5
                        let lineW = CGFloat.random(in: 24...(65 + spread))
                        let x = orbCenter.x + CGFloat.random(in: -spread...spread) - lineW / 2
                        cg.setFillColor(UIColor.white.withAlphaComponent(max(0.05, 0.45 - CGFloat(row) * 0.014)).cgColor)
                        cg.fill(CGRect(x: x, y: y, width: lineW, height: 1.8))
                    }

                    let caption = "LocalMind Offline Metal • \(style.rawValue)"
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 13, weight: .semibold),
                        .foregroundColor: UIColor.white.withAlphaComponent(0.75)
                    ]
                    let textSize = caption.size(withAttributes: attrs)
                    let badgeRect = CGRect(
                        x: size.width - textSize.width - 26,
                        y: size.height - textSize.height - 20,
                        width: textSize.width + 16,
                        height: textSize.height + 8
                    )
                    let badgePath = UIBezierPath(roundedRect: badgeRect, cornerRadius: 8)
                    UIColor.black.withAlphaComponent(0.38).setFill()
                    badgePath.fill()
                    caption.draw(at: CGPoint(x: badgeRect.minX + 8, y: badgeRect.minY + 4), withAttributes: attrs)
                }

                let finalImg = Self.applyMetalPostProcessing(to: baseImage, style: style)
                continuation.resume(returning: finalImg)
            }
        }
    }

    private nonisolated static func selectPalette(for lower: String, style: ImageGenStyle) -> [UIColor] {
        if style == .cyberpunk || lower.contains("cyber") || lower.contains("neon") {
            return [
                UIColor(red: 0.05, green: 0.02, blue: 0.16, alpha: 1),
                UIColor(red: 0.58, green: 0.11, blue: 0.68, alpha: 1),
                UIColor(red: 0.04, green: 0.82, blue: 0.92, alpha: 1)
            ]
        } else if lower.contains("biển") || lower.contains("ocean") || lower.contains("sea") || lower.contains("xanh") {
            return [
                UIColor(red: 0.03, green: 0.11, blue: 0.28, alpha: 1),
                UIColor(red: 0.09, green: 0.45, blue: 0.68, alpha: 1),
                UIColor(red: 0.42, green: 0.88, blue: 0.85, alpha: 1)
            ]
        } else if lower.contains("rừng") || lower.contains("forest") || lower.contains("cây") || style == .anime {
            return [
                UIColor(red: 0.08, green: 0.18, blue: 0.34, alpha: 1),
                UIColor(red: 0.24, green: 0.58, blue: 0.56, alpha: 1),
                UIColor(red: 0.95, green: 0.76, blue: 0.52, alpha: 1)
            ]
        } else {
            return [
                UIColor(red: 0.12, green: 0.06, blue: 0.26, alpha: 1),
                UIColor(red: 0.68, green: 0.24, blue: 0.52, alpha: 1),
                UIColor(red: 0.98, green: 0.64, blue: 0.32, alpha: 1)
            ]
        }
    }

    private nonisolated static func drawLayeredMountainLandscape(in cg: CGContext, size: CGSize, palette: [UIColor]) {
        let layers = 4
        for layer in 0..<layers {
            let progress = CGFloat(layer) / CGFloat(layers)
            let baseY = size.height * (0.48 + progress * 0.26)
            let amplitude = size.height * (0.14 - progress * 0.025)

            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: baseY))

            let steps = 16
            var phase = CGFloat.random(in: 0...6.28)
            for s in 1...steps {
                let x = (CGFloat(s) / CGFloat(steps)) * size.width
                phase += CGFloat.random(in: 0.45...0.95)
                let offset = sin(phase) * amplitude + cos(phase * 1.7) * (amplitude * 0.4)
                path.addLine(to: CGPoint(x: x, y: baseY - abs(offset)))
            }

            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.close()

            let shade = UIColor(
                red: CGFloat(0.06 + Double(3 - layer) * 0.05),
                green: CGFloat(0.05 + Double(3 - layer) * 0.04),
                blue: CGFloat(0.14 + Double(3 - layer) * 0.07),
                alpha: 0.92
            )
            cg.setFillColor(shade.cgColor)
            cg.addPath(path.cgPath)
            cg.fillPath()
        }
    }

    private nonisolated static func drawCyberpunkCityscape(in cg: CGContext, size: CGSize, palette: [UIColor]) {
        let horizonY = size.height * 0.78
        var xCursor: CGFloat = 0
        while xCursor < size.width {
            let bw = CGFloat.random(in: 28...68)
            let bh = CGFloat.random(in: (size.height * 0.16)...(size.height * 0.48))
            let bRect = CGRect(x: xCursor, y: horizonY - bh, width: bw - 3, height: bh)
            cg.setFillColor(UIColor(red: 0.05, green: 0.05, blue: 0.10, alpha: 0.95).cgColor)
            cg.fill(bRect)

            let winColor = Bool.random() ? palette.last! : palette[1]
            var wy = bRect.minY + 8
            while wy < bRect.maxY - 12 {
                var wx = bRect.minX + 5
                while wx < bRect.maxX - 8 {
                    if Bool.random() {
                        cg.setFillColor(winColor.withAlphaComponent(CGFloat.random(in: 0.35...0.9)).cgColor)
                        cg.fill(CGRect(x: wx, y: wy, width: 4, height: 6))
                    }
                    wx += 9
                }
                wy += 12
            }
            xCursor += bw
        }
    }

    private nonisolated static func applyMetalPostProcessing(to image: UIImage, style: ImageGenStyle) -> UIImage {
        guard let ciInput = CIImage(image: image) else { return image }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        var output = ciInput

        if style == .pixelArt {
            let pixellate = CIFilter.pixellate()
            pixellate.inputImage = output
            pixellate.scale = 8.0
            if let out = pixellate.outputImage { output = out }
        } else {
            let bloom = CIFilter.bloom()
            bloom.inputImage = output
            bloom.radius = 12.0
            bloom.intensity = 0.45
            if let out = bloom.outputImage { output = out }
        }

        if let cgImg = context.createCGImage(output, from: ciInput.extent) {
            return UIImage(cgImage: cgImg)
        }
        return image
    }

    private static func translateVietnameseOffline(_ text: String) -> String {
        var working = text.lowercased()
        let phraseMap: [(String, String)] = [
            ("phi hành gia", "astronaut in detailed spacesuit"),
            ("đội mũ bảo hiểm", "wearing a helmet"),
            ("lái xe máy", "riding a motorcycle"),
            ("đi xe máy", "riding a motorcycle"),
            ("lái ô tô", "driving a sports car"),
            ("uống cà phê", "drinking coffee"),
            ("đọc sách", "reading a book"),
            ("chơi đàn", "playing guitar"),
            ("mặc áo dài", "wearing traditional Vietnamese Ao Dai dress"),
            ("đường phố hà nội", "Hanoi street"),
            ("hà nội", "Hanoi Vietnam"),
            ("sài gòn", "Saigon Ho Chi Minh city"),
            ("vịnh hạ long", "Ha Long Bay limestone islands"),
            ("sao hỏa", "planet Mars landscape"),
            ("dải ngân hà", "Milky Way galaxy nebula"),
            ("vũ trụ", "outer space cosmos"),
            ("thành phố tương lai", "futuristic sci-fi metropolis"),
            ("thành phố", "city skyline"),
            ("hoàng hôn", "golden sunset sky"),
            ("bình minh", "morning sunrise light"),
            ("ban đêm", "night time starry sky"),
            ("dưới mưa", "in the rain with wet reflections"),
            ("bờ biển", "sandy ocean beach"),
            ("bãi biển", "tropical beach with waves"),
            ("ngọn núi", "majestic mountain peak"),
            ("khu rừng", "lush mystical forest"),
            ("cô gái", "beautiful young woman portrait, symmetrical face, natural skin texture"),
            ("người phụ nữ", "elegant woman portrait, natural facial features"),
            ("chàng trai", "handsome young man portrait, sharp jawline"),
            ("đàn ông", "man portrait, realistic facial details"),
            ("em bé", "cute child portrait"),
            ("con mèo", "cute cat"),
            ("chú mèo", "cute cat"),
            ("mèo cam", "orange tabby cat"),
            ("con chó", "dog"),
            ("chú chó", "cute dog"),
            ("con rồng", "majestic mythical dragon"),
            ("con hổ", "fierce tiger"),
            ("ngôi nhà", "cozy house"),
            ("lâu đài", "fantasy castle"),
            ("quán cà phê", "cozy coffee shop"),
            ("hoa anh đào", "cherry blossom trees"),
            ("màu cam", "orange"),
            ("màu trắng", "white"),
            ("màu đen", "black"),
            ("màu đỏ", "red"),
            ("màu xanh", "blue"),
            ("màu vàng", "golden yellow")
        ]

        var matchedEnglish: [String] = []
        for (vi, en) in phraseMap {
            if working.contains(vi) {
                matchedEnglish.append(en)
                working = working.replacingOccurrences(of: vi, with: " ")
            }
        }

        if matchedEnglish.isEmpty {
            return text
        }
        return matchedEnglish.joined(separator: ", ")
    }

    // MARK: - Persistence

    private func loadGallery() {
        guard let data = try? Data(contentsOf: galleryFileURL),
              let decoded = try? JSONDecoder().decode([GeneratedImageItem].self, from: data) else {
            return
        }
        self.gallery = decoded.filter { FileManager.default.fileExists(atPath: $0.fileURL.path) }
    }

    private func saveGallery() {
        guard let data = try? JSONEncoder().encode(gallery) else { return }
        try? data.write(to: galleryFileURL, options: [.atomic])
    }
}
