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
        self.kind = kind
        self.fileName = fileName
        self.relativePath = relativePath
        self.extractedContext = extractedContext
        self.width = width
        self.height = height
    }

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

    /// Memory-safe defaults optimized for iPhone 4GB RAM and up.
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

/// LM Link remote/LAN AI server configuration (LM Studio, Ollama, OpenAI-compatible).
struct LMLinkConfig: Codable, Equatable {
    var isEnabled: Bool
    var serverName: String
    var baseURL: String
    var apiKey: String
    var selectedRemoteModel: String
    var availableRemoteModels: [String]

    static let defaultConfig = LMLinkConfig(
        isEnabled: false,
        serverName: "Máy tính LAN (LM Studio / Ollama)",
        baseURL: "http://192.168.1.100:1234/v1",
        apiKey: "",
        selectedRemoteModel: "",
        availableRemoteModels: []
    )
}

/// AI Image Generation styles & aspect ratios.
enum ImageGenStyle: String, CaseIterable, Codable, Identifiable {
    case auto = "Tự động"
    case photorealistic = "Chân thực (8K Photo)"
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
            return "masterpiece, ultra detailed, dramatic lighting, high resolution"
        case .photorealistic:
            return "photorealistic, 8k uhd, DSLR photography, 35mm lens, natural cinematic lighting, sharp focus"
        case .anime:
            return "anime masterpiece, Studio Ghibli and Makoto Shinkai inspired, vibrant colors, cel shaded, detailed background"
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
    case landscape = "16:9 Ngang"
    case classic = "4:3 Cổ điển"

    var id: String { rawValue }

    var dimensions: (width: Int, height: Int) {
        switch self {
        case .square: return (768, 768)
        case .portrait: return (576, 1024)
        case .landscape: return (1024, 576)
        case .classic: return (896, 672)
        }
    }
}

enum ImageGenEngineMode: String, CaseIterable, Codable, Identifiable {
    case autoHybrid = "Tự động (Flux AI + Offline Metal)"
    case cloudFlux = "Flux AI (Chất lượng cao)"
    case offlineMetal = "Offline Metal Art (100% không mạng)"
    case lmLinkServer = "LM Link Server (PC / LAN)"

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
            prompt: "Bạn là nghệ sĩ thiết kế hình ảnh AI. Khi người dùng mô tả ý tưởng, hãy phát triển thành mô tả chi tiết về ánh sáng, bố cục, phong cách nghệ thuật và màu sắc."
        ),
        SystemPromptPreset(
            name: "Dịch thuật Đa ngữ",
            icon: "character.book.closed",
            prompt: "Bạn là biên dịch viên cao cấp thông thạo Việt - Anh - Trung - Nhật. Hãy dịch tự nhiên, chuẩn ngữ cảnh và giữ nguyên sắc thái câu."
        )
    ]
}
