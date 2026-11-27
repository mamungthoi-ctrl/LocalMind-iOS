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

struct ChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let role: MessageRole
    var content: String
    let timestamp: Date
    var metrics: GenerationMetrics?

    init(
        id: UUID = UUID(),
        role: MessageRole,
        content: String,
        timestamp: Date = Date(),
        metrics: GenerationMetrics? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.metrics = metrics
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

/// User-configurable generation & hardware parameters, tuned with safe defaults for 4GB RAM iPhones.
struct GenerationSettings: Codable, Equatable {
    var systemPrompt: String
    var temperature: Double
    var topP: Double
    var topK: Int
    var contextLength: Int
    var maxOutputTokens: Int
    var useMetalGPU: Bool
    var gpuLayers: Int
    var cpuThreads: Int

    static let defaultSystemPrompt = """
    Bạn là LocalMind, một trợ lý AI chạy hoàn toàn offline trên iPhone. Hãy trả lời chính xác, ngắn gọn, rõ ràng và thân thiện bằng tiếng Việt (trừ khi người dùng yêu cầu ngôn ngữ khác).
    """

    /// Memory-safe defaults optimized for iPhone 11 / 12 (4GB RAM).
    static var safe4GBDefaults: GenerationSettings {
        let cores = max(2, min(4, ProcessInfo.processInfo.processorCount - 2))
        return GenerationSettings(
            systemPrompt: defaultSystemPrompt,
            temperature: 0.7,
            topP: 0.9,
            topK: 40,
            contextLength: 1024,
            maxOutputTokens: 512,
            useMetalGPU: true,
            gpuLayers: 99,
            cpuThreads: cores
        )
    }
}

struct SystemPromptPreset: Identifiable {
    let id = UUID()
    let name: String
    let icon: String
    let prompt: String

    static let presets: [SystemPromptPreset] = [
        SystemPromptPreset(
            name: "Trợ lý Tiếng Việt",
            icon: "sparkles",
            prompt: GenerationSettings.defaultSystemPrompt
        ),
        SystemPromptPreset(
            name: "Lập trình viên",
            icon: "chevron.left.forwardslash.chevron.right",
            prompt: "Bạn là kỹ sư phần mềm giàu kinh nghiệm. Hãy giải thích ngắn gọn, đưa ra code sạch, dễ hiểu, có chú thích rõ ràng và dùng markdown code block."
        ),
        SystemPromptPreset(
            name: "Tóm tắt ngắn gọn",
            icon: "list.bullet.rectangle",
            prompt: "Hãy trả lời thật súc tích dưới dạng gạch đầu dòng, đi thẳng vào ý chính, không dài dòng."
        ),
        SystemPromptPreset(
            name: "Dịch Anh – Việt",
            icon: "character.book.closed",
            prompt: "Bạn là biên dịch viên chuyên nghiệp. Khi nhận văn bản tiếng Anh hãy dịch tự nhiên sang tiếng Việt; khi nhận tiếng Việt hãy dịch tự nhiên sang tiếng Anh."
        )
    ]
}
