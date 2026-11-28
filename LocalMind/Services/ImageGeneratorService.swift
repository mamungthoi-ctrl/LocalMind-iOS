import Foundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Multi-engine AI Image Generation Service for LocalMind AI:
/// 1. Automatic Vietnamese -> English Neural Translation (MyMemory Neural MT + Pollinations OpenAI LLM + local dictionary)
/// 2. Official Black Forest Labs FLUX.1-schnell GPU Cluster (`black-forest-labs-flux-1-schnell.hf.space` Gradio v5 API)
/// 3. Backup FLUX.1-merged & Pollinations Flux servers
/// 4. LM Link LAN Server generator (`/v1/images/generations`)
/// 5. 100% Offline Apple Metal Procedural Art (only when explicitly selected or device has zero internet)
@MainActor
final class ImageGeneratorService: ObservableObject {
    @Published var gallery: [GeneratedImageItem] = []
    @Published var isGeneratingImage: Bool = false
    @Published var statusText: String = ""
    @Published var selectedStyle: ImageGenStyle = .auto
    @Published var selectedAspectRatio: ImageAspectRatio = .square
    @Published var selectedEngine: ImageGenEngineMode = .autoHybrid

    private let galleryFileURL: URL
    private let imagesDirectory: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.galleryFileURL = docs.appendingPathComponent("generated_gallery.json")
        self.imagesDirectory = docs.appendingPathComponent("GeneratedImages", isDirectory: true)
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

        // Explicit slash commands
        let slashPrefixes = ["/image ", "/img ", "/draw ", "/ve ", "/taoanh "]
        for prefix in slashPrefixes {
            if lower.hasPrefix(prefix) {
                let rem = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                return rem.isEmpty ? trimmed : rem
            }
        }

        // Natural Vietnamese & English image generation triggers (ordered longest-first so prefixes strip cleanly)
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
                // Strip leading filler words like "về " if present
                if remainder.lowercased().hasPrefix("về ") {
                    remainder = String(remainder.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return remainder.isEmpty ? trimmed : remainder
            }
        }
        return nil
    }

    // MARK: - Vietnamese -> English Neural Prompt Translator

    /// Translates any Vietnamese image description into a precise English prompt so FLUX.1 / SDXL follows every single detail.
    static func translatePromptToEnglish(_ rawPrompt: String) async -> String {
        let cleaned = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "masterpiece digital illustration" }

        // 1. Primary: MyMemory Neural Machine Translation API (vi -> en, fast JSON response)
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

        // 3. Offline fallback: comprehensive Vietnamese phrase & keyword translation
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
                    "content": "You are an expert AI image prompt translator. Translate the user's Vietnamese image description into an accurate, detailed English prompt for FLUX.1 image generation. Keep every subject, action, color, object, setting, and detail requested by the user. Reply with ONLY the English prompt."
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
        let dims = chosenRatio.dimensions

        // Clean any accidental "🎨 Tạo ảnh AI:" prefix if passed from history
        let cleanUserPrompt = Self.detectImagePrompt(from: prompt) ?? prompt.replacingOccurrences(of: "🎨 Tạo ảnh AI:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)

        isGeneratingImage = true
        statusText = "Đang dịch & phân tích chi tiết yêu cầu của bạn..."
        defer {
            isGeneratingImage = false
            statusText = ""
        }

        // Step 1: Translate Vietnamese prompt into accurate English + apply style suffix
        let englishCore: String
        if let custom = customEnhancedPrompt, !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            englishCore = custom
        } else {
            englishCore = await Self.translatePromptToEnglish(cleanUserPrompt)
        }

        let finalPrompt = chosenStyle == .auto
            ? "\(englishCore), highly detailed, sharp focus, 8k resolution"
            : "\(englishCore), \(chosenStyle.promptSuffix)"

        var generatedUIImage: UIImage?
        var actualEngineName = "FLUX.1-schnell AI"

        // 1. Try LM Link server if explicitly selected
        if chosenEngine == .lmLinkServer && lmLinkConfig.isEnabled {
            statusText = "Đang kết nối LM Link Server để dựng ảnh..."
            if let img = try? await requestLMLinkImage(prompt: finalPrompt, width: dims.width, height: dims.height, config: lmLinkConfig) {
                generatedUIImage = img
                actualEngineName = "LM Link GPU"
            }
        }

        // 2. Try Real FLUX.1 & SDXL Diffusion Servers when in Auto Hybrid or Cloud Flux mode
        if generatedUIImage == nil && (chosenEngine == .autoHybrid || chosenEngine == .cloudFlux) {
            // 2A. Official Black Forest Labs FLUX.1-schnell Gradio GPU Cluster (Highest prompt accuracy!)
            statusText = "Đang vẽ ảnh bằng FLUX.1-schnell GPU (\(dims.width)×\(dims.height))..."
            if let fluxImg = try? await requestGradioFluxSchnell(
                spaceBaseURL: "https://black-forest-labs-flux-1-schnell.hf.space",
                prompt: finalPrompt,
                width: dims.width,
                height: dims.height
            ) {
                generatedUIImage = fluxImg
                actualEngineName = "FLUX.1-schnell (Black Forest Labs)"
            }

            // 2B. Backup Hugging Face FLUX.1-merged Space if primary is busy
            if generatedUIImage == nil {
                statusText = "Đang chuyển sang cụm GPU FLUX.1 dự phòng..."
                if let backupFlux = try? await requestGradioFluxSchnell(
                    spaceBaseURL: "https://multimodalart-flux-1-merged.hf.space",
                    prompt: finalPrompt,
                    width: dims.width,
                    height: dims.height
                ) {
                    generatedUIImage = backupFlux
                    actualEngineName = "FLUX.1-merged GPU"
                }
            }

            // 2C. Backup Pollinations Flux/Turbo with translated English prompt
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

        // 3. Only use Offline Metal Art if explicitly chosen OR if the iPhone is completely offline
        if generatedUIImage == nil {
            if chosenEngine == .cloudFlux {
                throw NSError(
                    domain: "LocalMind.ImageGen",
                    code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "Không thể kết nối tới máy chủ FLUX.1. Hãy kiểm tra kết nối Wi-Fi/4G và thử lại."]
                )
            }
            statusText = "Không có mạng Internet — đang vẽ nền nghệ thuật Offline bằng Apple Metal..."
            generatedUIImage = await renderOfflineMetalArt(
                originalPrompt: cleanUserPrompt,
                enhancedPrompt: finalPrompt,
                style: chosenStyle,
                width: dims.width,
                height: dims.height
            )
            actualEngineName = "Apple Metal Offline (Không có mạng)"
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

    // MARK: - Official FLUX.1-schnell Gradio v5 GPU Client

    private func requestGradioFluxSchnell(
        spaceBaseURL: String,
        prompt: String,
        width: Int,
        height: Int
    ) async throws -> UIImage {
        guard let callURL = URL(string: "\(spaceBaseURL)/gradio_api/call/infer") else {
            throw URLError(.badURL)
        }

        let payload: [String: Any] = [
            "data": [
                prompt,
                0,
                true,
                width,
                height,
                4
            ]
        ]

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

        guard let streamURL = URL(string: "\(spaceBaseURL)/gradio_api/call/infer/\(eventID)") else {
            throw URLError(.badURL)
        }

        var streamReq = URLRequest(url: streamURL)
        streamReq.timeoutInterval = 40.0
        streamReq.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (streamData, streamResp) = try await URLSession.shared.data(for: streamReq)
        guard let httpStream = streamResp as? HTTPURLResponse,
              (200...299).contains(httpStream.statusCode),
              let streamText = String(data: streamData, encoding: .utf8) else {
            throw URLError(.badServerResponse)
        }

        // Parse SSE lines for `data: [{"path": ..., "url": "..."}]`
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
        let seed = Int.random(in: 10000...999999)
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?&=+#%")
        let encodedPrompt = prompt.addingPercentEncoding(withAllowedCharacters: allowed) ?? "detailed+illustration"

        for modelName in ["flux", "turbo"] {
            let urlString = "https://image.pollinations.ai/prompt/\(encodedPrompt)?width=\(width)&height=\(height)&seed=\(seed)&nologo=true&model=\(modelName)"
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

    // MARK: - LM Link Local Server Image Generator

    private func requestLMLinkImage(prompt: String, width: Int, height: Int, config: LMLinkConfig) async throws -> UIImage {
        var cleanBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleanBase.hasSuffix("/") { cleanBase.removeLast() }
        guard let url = URL(string: "\(cleanBase)/images/generations") else {
            throw URLError(.badURL)
        }

        let payload: [String: Any] = [
            "prompt": prompt,
            "n": 1,
            "size": "\(width)x\(height)",
            "response_format": "b64_json"
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 45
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

                    // 1. Multi-stop atmospheric sky / backdrop gradient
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

                    // 2. Starfield / atmospheric bokeh particles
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

                    // 3. Celestial body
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

                    // 4. Scene Foreground Geometry
                    if lower.contains("city") || lower.contains("phố") || lower.contains("cyber") || lower.contains("neon") || style == .cyberpunk {
                        Self.drawCyberpunkCityscape(in: cg, size: size, palette: palette)
                    } else {
                        Self.drawLayeredMountainLandscape(in: cg, size: size, palette: palette)
                    }

                    // 5. Reflective water / mist horizon at bottom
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

                    // 6. Watermark badge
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
            ("cô gái", "beautiful young woman"),
            ("chàng trai", "handsome young man"),
            ("em bé", "cute child"),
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
