import Foundation

/// Persists conversations, generation settings, and LM Link config locally on-device.
@MainActor
final class ConversationStore: ObservableObject {
    @Published var conversations: [Conversation] = []
    @Published var activeConversationID: UUID?
    @Published var settings: GenerationSettings {
        didSet { saveSettings() }
    }
    @Published var lmLinkConfig: LMLinkConfig {
        didSet { saveLMLinkConfig() }
    }

    private let conversationsFileURL: URL
    private let settingsKey = "localmind.generation.settings.v2"
    private let lmLinkKey = "localmind.lmlink.config.v1"

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.conversationsFileURL = docs.appendingPathComponent("conversations.json")

        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode(GenerationSettings.self, from: data) {
            self.settings = decoded
        } else {
            self.settings = GenerationSettings.safe4GBDefaults
        }

        if let data = UserDefaults.standard.data(forKey: lmLinkKey),
           let decoded = try? JSONDecoder().decode(LMLinkConfig.self, from: data) {
            self.lmLinkConfig = decoded
        } else {
            self.lmLinkConfig = .defaultConfig
        }

        loadConversations()
        if conversations.isEmpty {
            createNewConversation()
        } else {
            activeConversationID = conversations.first?.id
        }
    }

    var activeConversation: Conversation? {
        guard let id = activeConversationID else { return conversations.first }
        return conversations.first { $0.id == id }
    }

    @discardableResult
    func createNewConversation() -> Conversation {
        if let current = activeConversation, current.messages.isEmpty {
            return current
        }
        let conv = Conversation()
        conversations.insert(conv, at: 0)
        activeConversationID = conv.id
        saveConversations()
        return conv
    }

    func selectConversation(_ id: UUID) {
        activeConversationID = id
    }

    func deleteConversation(id: UUID) {
        conversations.removeAll { $0.id == id }
        if activeConversationID == id {
            if let first = conversations.first {
                activeConversationID = first.id
            } else {
                createNewConversation()
                return
            }
        }
        saveConversations()
    }

    func deleteAllConversations() {
        conversations.removeAll()
        createNewConversation()
        saveConversations()
    }

    func clearActiveConversation() {
        guard let idx = activeIndex else { return }
        conversations[idx].messages.removeAll()
        conversations[idx].title = "Cuộc trò chuyện mới"
        conversations[idx].updatedAt = Date()
        saveConversations()
    }

    func appendMessage(_ message: ChatMessage) {
        guard let idx = activeIndex else { return }
        conversations[idx].messages.append(message)
        conversations[idx].updatedAt = Date()

        // Auto-generate title from the first user prompt
        if message.role == .user && conversations[idx].messages.filter({ $0.role == .user }).count == 1 {
            let trimmed = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let title = trimmed.count > 36 ? String(trimmed.prefix(36)) + "…" : trimmed
                conversations[idx].title = title
            } else if let firstAtt = message.attachments.first {
                conversations[idx].title = firstAtt.kind == .image ? "Phân tích ảnh" : firstAtt.fileName
            }
        }

        if idx != 0 {
            let moved = conversations.remove(at: idx)
            conversations.insert(moved, at: 0)
        }
        saveConversations()
    }

    func updateMessage(
        id: UUID,
        content: String,
        metrics: GenerationMetrics? = nil,
        attachments: [MessageAttachment]? = nil,
        persist: Bool = false
    ) {
        guard let cIdx = activeIndex,
              let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == id }) else {
            return
        }
        conversations[cIdx].messages[mIdx].content = content
        if let metrics = metrics {
            conversations[cIdx].messages[mIdx].metrics = metrics
        }
        if let attachments = attachments {
            conversations[cIdx].messages[mIdx].attachments = attachments
        }
        conversations[cIdx].updatedAt = Date()
        if persist {
            saveConversations()
        }
    }

    func resetSettingsTo4GBDefaults() {
        settings = GenerationSettings.safe4GBDefaults
    }

    private var activeIndex: Int? {
        guard let id = activeConversationID else { return conversations.isEmpty ? nil : 0 }
        return conversations.firstIndex { $0.id == id }
    }

    private func loadConversations() {
        guard let data = try? Data(contentsOf: conversationsFileURL),
              let decoded = try? JSONDecoder().decode([Conversation].self, from: data) else {
            return
        }
        self.conversations = decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveConversations() {
        guard let data = try? JSONEncoder().encode(conversations) else { return }
        try? data.write(to: conversationsFileURL, options: [.atomic])
    }

    private func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: settingsKey)
    }

    private func saveLMLinkConfig() {
        guard let data = try? JSONEncoder().encode(lmLinkConfig) else { return }
        UserDefaults.standard.set(data, forKey: lmLinkKey)
    }
}
