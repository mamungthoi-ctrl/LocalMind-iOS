import Foundation

/// Per-message inference performance metrics shown beneath each AI response.
struct GenerationMetrics: Codable, Equatable {
    let tokensGenerated: Int
    let promptTokens: Int
    let tokensPerSecond: Double
    let timeToFirstTokenSec: Double
    let totalDurationSec: Double
    let modelName: String
}

enum MessageRole: String, Codable {
    case system
    case user
    case assistant
}

/// Image or document attachment included with a chat message.
struct MessageAttachment: Identifiable, Codable, Equatable {
    enum AttachmentKind: String, Codable {
        case image
        case document
        case generatedImage
    }

    let id: UUID
    let kind: AttachmentKind
    let fileName: String
    /// Relative path inside Documents directory (e.g. "Attachments/img_123.jpg" or "GeneratedImages/gen_123.png")
    let relativePath: String
    /// Extracted OCR / document text or generation prompt
    let extractedContext: String
    let width: Int?
    let height: Int?

    init(
        id: UUID = UUID(),
        kind: AttachmentKind,
        fileName: String,
        relativePath: String,
        extractedContext: String = "",
        width: Int? = nil,
        height: Int? = nil
    ) {
        self.id = id
        self.kind = roleKind(kind)
        self.fileName = fileName
        self.relativePath = relativePath
        self.extractedContext = extractedContext
        self.width = width
        self.height = height
    }

    private func roleKind(_ k: AttachmentKind) -> AttachmentKind { k }

    var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent(relativePath)
    }
}

struct ChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let role: MessageRole
    var content: String
    let timestamp: Date
    var metrics: GenerationMetrics?
    var attachments: [MessageAttachment]
    var isThinkingEnabled: Bool

    init(
        id: UUID = UUID(),
        role: MessageRole,
        content: String,
        timestamp: Date = Date(),
        metrics: GenerationMetrics? = nil,
        attachments: [MessageAttachment] = [],
        isThinkingEnabled: Bool = false
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.metrics = metrics
        self.attachments = attachments
        self.isThinkingEnabled = isThinkingEnabled
    }

    /// Parses `<think>...</think>` blocks from content for collapsible reasoning UI.
    var parsedThinkingAndAnswer: (thinking: String?, answer: String, isCurrentlyThinking: Bool) {
        let raw = content
        guard let startRange = raw.range(of: "<think>") else {
            return (nil, raw, false)
        }
        let afterStart = raw[startRange.upperBound...]
        if let endRange = afterStart.range(of: "</think>") {
            let thought = String(afterStart[..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let remainder = String(afterStart[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (thought.isEmpty ? nil : thought, remainder, false)
        } else {
            let ongoingThought = String(afterStart).trimmingCharacters(in: .whitespacesAndNewlines)
            return (ongoingThought, "", true)
        }
    }
}

struct Conversation: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var messages: [ChatMessage]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "Cuộc trò chuyện mới",
        messages: [ChatMessage] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Temperature preset modes matching the Personalization screen in the video.
enum TemperaturePreset: String, CaseIterable, Codable, Identifiable {
    case defaultMode = "Mặc định"
    case precise = "Chính xác (0.2)"
    case balanced = "Cân bằng (0.7)"
    case creative = "Sáng tạo (1.0)"
    case custom = "Tùy chỉnh"

    var id: String { rawValue }

    var numericValue: Double? {
        switch self {
        case .defaultMode, .balanced: return 0.7
        case .precise: return 0.2
        case .creative: return 1.0
        case .custom: return nil
        }
    }
}

/// User-configurable generation, personalization & hardware parameters.
struct GenerationSettings: Codable, Equatable {
    var customInstructionsEnabled: Bool
    var systemPrompt: String
    var temperaturePreset: TemperaturePreset
    var temperature: Double
    var topP: Double
    var topK: Int
    var repeatPenalty: Double
    var minP: Double
    var contextLength: Int
    var maxOutputTokens: Int
    var useMetalGPU: Bool
    var gpuLayers: Int
    var cpuThreads: Int
    var showKeyboardOnLaunch: Bool
    var thinkingModeEnabled: Bool

    static let defaultSystemPrompt = """
    Bạn là LocalMind AI, trợ lý AI đa phương thức thông minh chạy trực tiếp trên iPhone. Hãy trả lời chính xác, sâu sắc, rõ ràng và tự nhiên bằng tiếng Việt (trừ khi người dùng yêu cầu ngôn ngữ khác).
    """

    static var safe4GBDefaults: GenerationSettings {
        let cores = max(2, min(4, ProcessInfo.processInfo.processorCount - 2))
        return GenerationSettings(
            customInstructionsEnabled: true,
            systemPrompt: defaultSystemPrompt,
            temperaturePreset: .defaultMode,
            temperature: 0.7,
            topP: 0.9,
            topK: 40,
            repeatPenalty: 1.12,
            minP: 0.05,
            contextLength: 2048,
            maxOutputTokens: 768,
            useMetalGPU: true,
            gpuLayers: 99,
            cpuThreads: cores,
            showKeyboardOnLaunch: false,
            thinkingModeEnabled: false
        )
    }
}

/// LM Link remote/LAN AI server configuration (LM Studio, Ollama, sd.cpp, Wan2GP, OpenAI-compatible).
struct LMLinkConfig: Codable, Equatable {
    var isEnabled: Bool
    var serverName: String
    var baseURL: String
    var apiKey: String
    var selectedRemoteModel: String
    var availableRemoteModels: [String]

    static let defaultConfig = LMLinkConfig(
        isEnabled: false,
        serverName: "Máy tính LAN (LM Studio / Ollama / sd.cpp)",
        baseURL: "http://192.168.1.100:1234/v1",
        apiKey: "",
        selectedRemoteModel: "",
        availableRemoteModels: []
    )
}

// MARK: - Open-Generative-AI Studio Models, Camera Rig & Prompt Enhancers

/// Image generation models integrated from `Open-Generative-AI-main` (`localModels.js` & `muapi.js`).
enum OpenGenImageModel: String, CaseIterable, Codable, Identifiable {
    case fluxDevPortrait = "FLUX.1-Dev 28-Step (Chân dung & Con người sắc nét)"
    case fluxSchnell = "FLUX.1-Schnell (Tốc độ cao 4-Step)"
    case realisticVisionV51 = "Realistic Vision v5.1 (Chân dung thực tế)"
    case zImageTurbo = "Z-Image Turbo (6B Diffusion Transformer)"
    case zImageBase = "Z-Image Base (50-Step Chi tiết cao)"
    case dreamshaper8 = "DreamShaper 8 (Chân dung & Nghệ thuật)"
    case anythingV5 = "Anything v5 (Anime & Minh họa)"
    case sdxlBase = "SDXL Base 1.0 (Độ phân giải cao)"
    case muapiMidjourneyV7 = "Midjourney v7 (MuAPI Studio)"
    case muapiImagen4 = "Google Imagen 4 (MuAPI Studio)"
    case muapiQwenImage = "Qwen-Image 20B (MuAPI / Wan2GP)"

    var id: String { rawValue }

    var shortBadge: String {
        switch self {
        case .fluxDevPortrait: return "FLUX.1-Dev (28 Steps)"
        case .fluxSchnell: return "FLUX.1-Schnell"
        case .realisticVisionV51: return "Realistic Vision 5.1"
        case .zImageTurbo: return "Z-Image Turbo 6B"
        case .zImageBase: return "Z-Image Base 6B"
        case .dreamshaper8: return "DreamShaper 8"
        case .anythingV5: return "Anything v5"
        case .sdxlBase: return "SDXL 1.0"
        case .muapiMidjourneyV7: return "Midjourney v7"
        case .muapiImagen4: return "Imagen 4"
        case .muapiQwenImage: return "Qwen-Image 20B"
        }
    }

    var defaultSteps: Int {
        switch self {
        case .fluxDevPortrait: return 28
        case .fluxSchnell: return 4
        case .zImageTurbo: return 8
        case .zImageBase: return 35
        case .realisticVisionV51: return 25
        case .dreamshaper8: return 20
        case .anythingV5: return 20
        case .sdxlBase: return 28
        case .muapiMidjourneyV7, .muapiImagen4, .muapiQwenImage: return 25
        }
    }

    var defaultGuidance: Double {
        switch self {
        case .fluxDevPortrait: return 3.5
        case .fluxSchnell, .zImageTurbo: return 1.0
        case .realisticVisionV51, .anythingV5: return 7.0
        default: return 7.5
        }
    }

    /// Corresponding endpoint in `Open-Generative-AI` MuAPI (`https://api.muapi.ai/api/v1/{endpoint}`).
    var muapiEndpoint: String {
        switch self {
        case .fluxDevPortrait, .realisticVisionV51, .zImageBase, .dreamshaper8, .sdxlBase:
            return "flux-dev"
        case .fluxSchnell, .zImageTurbo:
            return "flux-schnell"
        case .anythingV5:
            return "flux-dev"
        case .muapiMidjourneyV7:
            return "midjourney-v7-text-to-image"
        case .muapiImagen4:
            return "google-imagen4"
        case .muapiQwenImage:
            return "qwen-image"
        }
    }

    /// Model-specific quality & portrait prompt tuning.
    var modelQualityModifier: String {
        switch self {
        case .fluxDevPortrait, .realisticVisionV51:
            return "photorealistic portrait, natural skin texture, symmetrical facial features, detailed eyes with catchlights, realistic hands, 85mm portrait lens, studio lighting"
        case .dreamshaper8:
            return "DreamShaper aesthetic, cinematic portrait and scenery, finely detailed face, dramatic rim lighting, masterpiece"
        case .anythingV5:
            return "high quality anime illustration, detailed anime face and eyes, vibrant cel shading, clean lineart"
        case .zImageTurbo, .zImageBase:
            return "Tongyi-MAI Z-Image diffusion transformer aesthetic, ultra crisp details, natural proportions, high dynamic range"
        default:
            return "masterpiece, ultra-detailed, 8K resolution, sharp focus"
        }
    }
}

/// Cinema Camera Body presets ported from `Open-Generative-AI-main/src/lib/promptUtils.js` (`CAMERA_MAP`).
enum CinemaCameraBody: String, CaseIterable, Codable, Identifiable {
    case none = "Mặc định"
    case fullFrameCine = "Full-Frame Cine Digital"
    case modular8K = "Modular 8K Digital"
    case grandFormat70mm = "Grand Format 70mm Film"
    case studioS35 = "Studio Digital S35"
    case classic16mm = "Classic 16mm Film"
    case premiumLargeFormat = "Premium Large Format Digital"

    var id: String { rawValue }

    var promptFragment: String? {
        switch self {
        case .none: return nil
        case .modular8K: return "shot on a modular 8K digital cinema camera"
        case .fullFrameCine: return "shot on a full-frame digital cinema camera"
        case .grandFormat70mm: return "shot on a grand format 70mm film camera"
        case .studioS35: return "shot on a Super 35 studio digital camera"
        case .classic16mm: return "shot on a classic 16mm film camera"
        case .premiumLargeFormat: return "shot on a premium large-format digital cinema camera"
        }
    }
}

/// Cinema Lens presets ported from `Open-Generative-AI-main/src/lib/promptUtils.js` (`LENS_MAP`).
enum CinemaLensType: String, CaseIterable, Codable, Identifiable {
    case none = "Mặc định"
    case swirlBokehPortrait = "Swirl Bokeh Portrait (Chân dung)"
    case premiumModernPrime = "Premium Modern Prime"
    case clinicalSharpPrime = "Clinical Sharp Prime"
    case warmCinemaPrime = "Warm Cinema Prime"
    case classicAnamorphic = "Classic Anamorphic"
    case cinemaPrime70s = "70s Cinema Prime"
    case halationDiffusion = "Halation Diffusion"
    case extremeMacro = "Extreme Macro"

    var id: String { rawValue }

    var promptFragment: String? {
        switch self {
        case .none: return nil
        case .swirlBokehPortrait: return "using a swirl bokeh portrait lens"
        case .premiumModernPrime: return "using a premium modern prime lens"
        case .clinicalSharpPrime: return "using an ultra-sharp clinical prime lens"
        case .warmCinemaPrime: return "using a warm-toned cinema prime lens"
        case .classicAnamorphic: return "using a classic anamorphic lens"
        case .cinemaPrime70s: return "using a 1970s cinema prime lens"
        case .halationDiffusion: return "using a halation diffusion filter"
        case .extremeMacro: return "using an extreme macro lens"
        }
    }
}

/// Focal length & aperture presets ported from `Open-Generative-AI-main/src/lib/promptUtils.js`.
enum CinemaFocalLength: Int, CaseIterable, Codable, Identifiable {
    case mm24 = 24
    case mm35 = 35
    case mm50 = 50
    case mm85 = 85

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .mm24: return "24mm (Góc rộng)"
        case .mm35: return "35mm (Đời thường)"
        case .mm50: return "50mm (Tiêu chuẩn)"
        case .mm85: return "85mm (Chân dung đẹp nhất)"
        }
    }

    var promptFragment: String {
        switch self {
        case .mm24: return "at 24mm (wide-angle dynamic perspective)"
        case .mm35: return "at 35mm (natural cinematic perspective)"
        case .mm50: return "at 50mm (standard portrait perspective)"
        case .mm85: return "at 85mm (classic flattering portrait perspective)"
        }
    }
}

enum CinemaAperture: String, CaseIterable, Codable, Identifiable {
    case f1_4 = "f/1.4"
    case f4 = "f/4"
    case f11 = "f/11"

    var id: String { rawValue }

    var promptFragment: String {
        switch self {
        case .f1_4: return "aperture f/1.4, shallow depth of field, creamy bokeh"
        case .f4: return "aperture f/4, balanced depth of field"
        case .f11: return "aperture f/11, deep focus clarity, sharp foreground to background"
        }
    }
}

/// One-tap prompt enhancement tags ported from `Open-Generative-AI-main/src/lib/promptUtils.js` (`ENHANCE_TAGS`).
struct OpenGenEnhanceTag: Identifiable, Hashable {
    let id = UUID()
    let category: String
    let labelVi: String
    let tagEn: String

    static let allTags: [OpenGenEnhanceTag] = [
        OpenGenEnhanceTag(category: "Chân dung", labelVi: "Mặt cân đối & Da tự nhiên", tagEn: "symmetrical face, natural skin texture, detailed eyes with catchlight"),
        OpenGenEnhanceTag(category: "Chất lượng", labelVi: "Nhiếp ảnh chuyên nghiệp 8K", tagEn: "professional photography, ultra-detailed, 8K resolution, award-winning"),
        OpenGenEnhanceTag(category: "Ánh sáng", labelVi: "Ánh sáng Điện ảnh Studio", tagEn: "cinematic studio lighting, soft diffused light, volumetric rays"),
        OpenGenEnhanceTag(category: "Ánh sáng", labelVi: "Giờ vàng (Golden Hour)", tagEn: "golden hour warm sunlight, soft rim light"),
        OpenGenEnhanceTag(category: "Bầu không khí", labelVi: "Sắc nét HDR", tagEn: "high dynamic range, natural color science, sharp focus"),
        OpenGenEnhanceTag(category: "Thời trang", labelVi: "Chân dung tạp chí Vogue", tagEn: "high fashion editorial portrait, Vogue aesthetic, 85mm f/1.4")
    ]
}

/// AI Image Generation styles & aspect ratios.
enum ImageGenStyle: String, CaseIterable, Codable, Identifiable {
    case auto = "Tự động"
    case photorealistic = "Chân dung & Thực tế (8K)"
    case anime = "Anime / Ghibli"
    case cyberpunk = "Cyberpunk Neon"
    case digitalArt = "Digital Art 3D"
    case oilPainting = "Tranh sơn dầu"
    case watercolor = "Màu nước"
    case pixelArt = "Pixel Art"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .auto: return "sparkles"
        case .photorealistic: return "camera.aperture"
        case .anime: return "wand.and.stars"
        case .cyberpunk: return "bolt.shield.fill"
        case .digitalArt: return "cube.transparent.fill"
        case .oilPainting: return "paintpalette.fill"
        case .watercolor: return "drop.halffull"
        case .pixelArt: return "square.grid.3x3.fill"
        }
    }

    var promptSuffix: String {
        switch self {
        case .auto:
            return "masterpiece, ultra detailed, natural proportions, dramatic lighting, high resolution"
        case .photorealistic:
            return "photorealistic, 8k uhd, DSLR portrait photography, 85mm f/1.4 prime lens, natural skin texture, symmetrical facial features, detailed eyes, natural cinematic lighting, sharp focus"
        case .anime:
            return "anime masterpiece, Studio Ghibli and Makoto Shinkai inspired, detailed expressive eyes, vibrant colors, cel shaded, detailed background"
        case .cyberpunk:
            return "cyberpunk futuristic neon city aesthetic, volumetric fog, glowing reflections, synthwave lighting, octane render"
        case .digitalArt:
            return "3D digital illustration, Unreal Engine 5 render, Pixar and Disney concept art style, global illumination"
        case .oilPainting:
            return "classical oil painting on canvas, expressive brush strokes, rich texture, dramatic chiaroscuro lighting"
        case .watercolor:
            return "delicate watercolor illustration, soft pastel wash, artistic ink outlines, fine art paper texture"
        case .pixelArt:
            return "16-bit retro pixel art masterpiece, isometric detail, vibrant dithering, nostalgia game aesthetic"
        }
    }
}

enum ImageAspectRatio: String, CaseIterable, Codable, Identifiable {
    case square = "1:1 Vuông"
    case portrait = "9:16 Dọc"
    case classicPortrait = "3:4 Chân dung"
    case landscape = "16:9 Ngang"
    case classic = "4:3 Cổ điển"

    var id: String { rawValue }

    var apiString: String {
        switch self {
        case .square: return "1:1"
        case .portrait: return "9:16"
        case .classicPortrait: return "3:4"
        case .landscape: return "16:9"
        case .classic: return "4:3"
        }
    }

    var dimensions: (width: Int, height: Int) {
        switch self {
        case .square: return (1024, 1024)
        case .portrait: return (576, 1024)
        case .classicPortrait: return (768, 1024)
        case .landscape: return (1024, 576)
        case .classic: return (1024, 768)
        }
    }
}

enum ImageGenEngineMode: String, CaseIterable, Codable, Identifiable {
    case autoHybrid = "Open-Generative-AI (FLUX.1-Dev 28-Step + Schnell)"
    case muapiStudio = "MuAPI Cloud Studio (600+ Models)"
    case lmLinkServer = "Local sd.cpp / Wan2GP / LM Link PC"
    case offlineMetal = "Offline Metal Art (100% không mạng)"

    var id: String { rawValue }
}

struct GeneratedImageItem: Identifiable, Codable, Equatable {
    let id: UUID
    let prompt: String
    let enhancedPrompt: String
    let style: String
    let aspectRatio: String
    let engineUsed: String
    let relativePath: String
    let createdAt: Date
    let width: Int
    let height: Int

    var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent(relativePath)
    }
}

struct SystemPromptPreset: Identifiable {
    let id = UUID()
    let name: String
    let icon: String
    let prompt: String

    static let presets: [SystemPromptPreset] = [
        SystemPromptPreset(
            name: "Trợ lý Đa năng",
            icon: "sparkles",
            prompt: GenerationSettings.defaultSystemPrompt
        ),
        SystemPromptPreset(
            name: "Chuyên gia Suy luận",
            icon: "lightbulb.fill",
            prompt: "Bạn là chuyên gia phân tích logic. Hãy suy nghĩ từng bước rõ ràng, lập luận chặt chẽ trước khi đưa ra kết luận cuối cùng."
        ),
        SystemPromptPreset(
            name: "Kỹ sư Lập trình",
            icon: "chevron.left.forwardslash.chevron.right",
            prompt: "Bạn là kỹ sư phần mềm cao cấp. Hãy giải thích ngắn gọn, viết code tối ưu, dễ hiểu, có chú thích rõ ràng và dùng markdown code block."
        ),
        SystemPromptPreset(
            name: "Chuyên gia Tạo Prompt Ảnh",
            icon: "wand.and.stars",
            prompt: "Bạn là nghệ sĩ nhiếp ảnh và thiết kế hình ảnh AI từ Open Generative AI. Khi người dùng mô tả ý tưởng, hãy phát triển thành mô tả chi tiết về ống kính (85mm f/1.4), ánh sáng điện ảnh, bố cục và thần thái chân dung."
        ),
        SystemPromptPreset(
            name: "Dịch thuật Đa ngữ",
            icon: "character.book.closed",
            prompt: "Bạn là biên dịch viên cao cấp thông thạo Việt - Anh - Trung - Nhật. Hãy dịch tự nhiên, chuẩn ngữ cảnh và giữ nguyên sắc thái câu."
        )
    ]
}
