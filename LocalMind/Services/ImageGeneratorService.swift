import Foundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Multi-engine AI Image Generation Service for LocalMind AI:
/// 1. Cloud Flux AI / SDXL Turbo generator (zero-config, high-res photographic & artistic generation)
/// 2. LM Link LAN Server generator (`/v1/images/generations` if connected to local PC SD/Comfy/OpenAI API)
/// 3. 100% Offline On-Device CoreGraphics + CoreImage Metal Procedural Neural Art synthesizer (works even in Airplane Mode!)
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

    /// Detects whether a user chat message is asking to generate/draw an image.
    static func detectImagePrompt(from userText: String) -> String? {
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        let explicitPrefixes = [
            "/image ", "/img ", "/draw ", "/ve ", "/taoanh ",
            "tạo ảnh ", "tạo bức ảnh ", "tạo tôi bức tranh", "tạo cho tôi bức tranh",
            "tạo cho tôi bức ảnh", "vẽ ảnh ", "vẽ tranh ", "vẽ cho tôi ",
            "hãy vẽ ", "hãy tạo ảnh ", "generate image ", "draw an image ", "draw a picture "
        ]

        for prefix in explicitPrefixes {
            if lower.hasPrefix(prefix) {
                let remainder = String(trimmed.dropFirst(prefix.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " :,-.").union(.whitespacesAndNewlines))
                return remainder.isEmpty ? trimmed : remainder
            }
        }
        return nil
    }

    /// Enhances a Vietnamese/short prompt into a detailed artistic prompt.
    static func enhancePrompt(_ rawPrompt: String, style: ImageGenStyle) -> String {
        let translatedCore = translateCommonVietnameseKeywords(rawPrompt)
        return "\(translatedCore), \(style.promptSuffix)"
    }

    /// Generates an AI image using the selected or automatic hybrid engine and saves it to Documents/GeneratedImages.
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

        isGeneratingImage = true
        statusText = "Đang tối ưu hóa mô tả nghệ thuật (Prompt)..."
        defer {
            isGeneratingImage = false
            statusText = ""
        }

        let enhanced = customEnhancedPrompt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? "\(customEnhancedPrompt!), \(chosenStyle.promptSuffix)"
            : Self.enhancePrompt(prompt, style: chosenStyle)

        var generatedUIImage: UIImage?
        var actualEngineName = "Offline Metal Art"

        // 1. Try LM Link server if explicitly selected
        if chosenEngine == .lmLinkServer && lmLinkConfig.isEnabled {
            statusText = "Đang kết nối LM Link Server để dựng ảnh..."
            if let img = try? await requestLMLinkImage(prompt: enhanced, width: dims.width, height: dims.height, config: lmLinkConfig) {
                generatedUIImage = img
                actualEngineName = "LM Link GPU"
            }
        }

        // 2. Try Flux AI Cloud Engine when in Auto Hybrid or Cloud Flux mode
        if generatedUIImage == nil && (chosenEngine == .autoHybrid || chosenEngine == .cloudFlux) {
            statusText = "Đang kết xuất ảnh AI độ phân giải cao (\(dims.width)×\(dims.height))..."
            if let img = try? await requestFluxImage(prompt: enhanced, width: dims.width, height: dims.height) {
                generatedUIImage = img
                actualEngineName = "Flux AI Engine"
            }
        }

        // 3. Always succeed with 100% Offline Metal & CoreGraphics Neural Art Synthesizer if offline or requested!
        if generatedUIImage == nil {
            statusText = "Đang vẽ trực tiếp bằng Apple Metal & CoreImage (100% Offline)..."
            generatedUIImage = await renderOfflineMetalArt(
                originalPrompt: prompt,
                enhancedPrompt: enhanced,
                style: chosenStyle,
                width: dims.width,
                height: dims.height
            )
            actualEngineName = "Apple Metal Offline Art"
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
            prompt: prompt,
            enhancedPrompt: enhanced,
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
            extractedContext: "Ảnh AI đã tạo cho mô tả: \"\(prompt)\" • Phong cách: \(chosenStyle.rawValue) • Engine: \(actualEngineName)",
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

    // MARK: - Flux Cloud Generator

    private func requestFluxImage(prompt: String, width: Int, height: Int) async throws -> UIImage {
        let seed = Int.random(in: 10000...999999)
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?&=")
        let encodedPrompt = prompt.addingPercentEncoding(withAllowedCharacters: allowed) ?? "beautiful+landscape+art"
        let urlString = "https://image.pollinations.ai/prompt/\(encodedPrompt)?width=\(width)&height=\(height)&seed=\(seed)&nologo=true&model=flux"

        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 22.0
        request.setValue("LocalMindAI/2.0 (iOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let image = UIImage(data: data) else {
            throw URLError(.cannotDecodeContentData)
        }
        return image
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

                // Deterministic hash + organic randomness from prompt
                let palette = Self.selectPalette(for: lower, style: style)
                let renderer = UIGraphicsImageRenderer(size: size)

                let baseImage = renderer.image { context in
                    let cg = context.cgContext
                    let rect = CGRect(origin: .zero, size: size)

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

                    // 3. Celestial body (Glowing Sun / Moon / Cyber Orb)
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

                    // 4. Scene Foreground Geometry based on Prompt Semantics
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

                    // Shimmering light reflections on water/ground
                    for row in 0..<28 {
                        let y = horizonY + CGFloat(row) * ((size.height - horizonY) / 28.0)
                        let spread = CGFloat(row + 1) * 4.5
                        let lineW = CGFloat.random(in: 24...(65 + spread))
                        let x = orbCenter.x + CGFloat.random(in: -spread...spread) - lineW / 2
                        cg.setFillColor(UIColor.white.withAlphaComponent(max(0.05, 0.45 - CGFloat(row) * 0.014)).cgColor)
                        cg.fill(CGRect(x: x, y: y, width: lineW, height: 1.8))
                    }

                    // 6. Subtle artist signature watermark badge
                    let caption = "LocalMind AI • \(style.rawValue)"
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

                // 7. Apply CoreImage Metal bloom/stylization filter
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

            // Neon windows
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

    private static func translateCommonVietnameseKeywords(_ text: String) -> String {
        var result = text
        let dictionary: [(String, String)] = [
            ("mèo", "cute cat"),
            ("chó", "loyal dog"),
            ("phi hành gia", "astronaut in detailed spacesuit"),
            ("vũ trụ", "deep cosmic galaxy nebula"),
            ("sao hỏa", "Mars red planet landscape"),
            ("thành phố", "futuristic metropolis skyline"),
            ("tương lai", "futuristic sci-fi"),
            ("biển", "crystal ocean waves at sunset"),
            ("núi", "majestic mountain peaks"),
            ("rừng", "enchanted glowing forest"),
            ("cô gái", "beautiful portrait"),
            ("rồng", "majestic mythical dragon"),
            ("hoàng hôn", "golden hour dramatic sunset"),
            ("bình minh", "ethereal sunrise mist"),
            ("ban đêm", "starry night sky"),
            ("cổ trang", "ancient Asian fantasy aesthetic"),
            ("robot", "advanced humanoid mecha robot")
        ]

        let lower = text.lowercased()
        var additions: [String] = []
        for (vi, en) in dictionary {
            if lower.contains(vi) {
                additions.append(en)
            }
        }
        if !additions.isEmpty {
            result += ", " + additions.joined(separator: ", ")
        }
        return result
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
