import Foundation
import UIKit

/// Client for "LM Link" — connects LocalMind AI on iPhone to a PC running LM Studio, Ollama,
/// llama.cpp server, or any OpenAI-compatible API endpoint over local Wi-Fi / Hotspot or cloud.
actor LMLinkService {
    static let shared = LMLinkService()

    struct OpenAIChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
            }
            struct Delta: Decodable {
                let content: String?
            }
            let message: Message?
            let delta: Delta?
        }
        let choices: [Choice]
    }

    struct ModelsListResponse: Decodable {
        struct ModelItem: Decodable {
            let id: String
        }
        let data: [ModelItem]
    }

    /// Probes the configured LM Link server and fetches available model IDs (`/v1/models`).
    func fetchAvailableModels(config: LMLinkConfig) async throws -> [String] {
        let cleanBase = normalizeBaseURL(config.baseURL)
        guard let url = URL(string: "\(cleanBase)/models") else {
            throw NSError(domain: "LMLink", code: -1, userInfo: [NSLocalizedDescriptionKey: "Địa chỉ URL máy chủ LM Link không hợp lệ."])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6.0
        if !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "LMLink", code: -2, userInfo: [NSLocalizedDescriptionKey: "Không kết nối được tới LM Link Server. Hãy kiểm tra IP và cổng trên máy tính."])
        }

        let decoded = try JSONDecoder().decode(ModelsListResponse.self, from: data)
        return decoded.data.map { $0.id }
    }

    /// Streams chat completion from LM Link Server (supports text + base64 vision images).
    func streamChat(
        messages: [ChatMessage],
        settings: GenerationSettings,
        config: LMLinkConfig,
        onChunk: @escaping @Sendable (String, GenerationProgress) async -> Void
    ) async throws -> GenerationMetrics {
        let cleanBase = normalizeBaseURL(config.baseURL)
        guard let url = URL(string: "\(cleanBase)/chat/completions") else {
            throw NSError(domain: "LMLink", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL LM Link không hợp lệ."])
        }

        var apiMessages: [[String: Any]] = []
        let sysPrompt = settings.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if settings.customInstructionsEnabled && !sysPrompt.isEmpty {
            apiMessages.append([
                "role": "system",
                "content": sysPrompt
            ])
        }

        for msg in messages where msg.role != .system {
            let imageAttachments = msg.attachments.filter { $0.kind == .image }
            if !imageAttachments.isEmpty && msg.role == .user {
                var contentArray: [[String: Any]] = [
                    ["type": "text", "text": msg.content]
                ]
                for att in imageAttachments {
                    if let data = try? Data(contentsOf: att.fileURL) {
                        let b64 = data.base64EncodedString()
                        contentArray.append([
                            "type": "image_url",
                            "image_url": ["url": "data:image/jpeg;base64,\(b64)"]
                        ])
                    }
                }
                apiMessages.append([
                    "role": msg.role.rawValue,
                    "content": contentArray
                ])
            } else {
                var textContent = msg.content
                for att in msg.attachments where !att.extractedContext.isEmpty {
                    textContent += "\n\n\(att.extractedContext)"
                }
                if !textContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    apiMessages.append([
                        "role": msg.role.rawValue,
                        "content": textContent
                    ])
                }
            }
        }

        let modelID = config.selectedRemoteModel.isEmpty
            ? (config.availableRemoteModels.first ?? "local-model")
            : config.selectedRemoteModel

        let body: [String: Any] = [
            "model": modelID,
            "messages": apiMessages,
            "temperature": settings.temperature,
            "top_p": settings.topP,
            "max_tokens": settings.maxOutputTokens,
            "stream": true
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120
        if !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let startDate = Date()
        var firstTokenDate: Date?
        var tokenCount = 0

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "LMLink", code: -3, userInfo: [NSLocalizedDescriptionKey: "Máy chủ LM Link trả về lỗi kết nối."])
        }

        for try await line in bytes.lines {
            if Task.isCancelled { break }
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let jsonData = payload.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(OpenAIChatResponse.self, from: jsonData),
                  let piece = decoded.choices.first?.delta?.content ?? decoded.choices.first?.message?.content,
                  !piece.isEmpty else {
                continue
            }

            let now = Date()
            if firstTokenDate == nil { firstTokenDate = now }
            tokenCount += 1
            let elapsed = max(0.001, now.timeIntervalSince(firstTokenDate ?? startDate))
            let tps = Double(tokenCount) / elapsed
            let progress = GenerationProgress(
                tokensGenerated: tokenCount,
                tokensPerSecond: tps,
                contextUsed: tokenCount,
                contextCapacity: settings.contextLength
            )
            await onChunk(piece, progress)
        }

        let endDate = Date()
        let totalDur = max(0.001, endDate.timeIntervalSince(startDate))
        let genDur = max(0.001, endDate.timeIntervalSince(firstTokenDate ?? startDate))
        let ttft = (firstTokenDate ?? endDate).timeIntervalSince(startDate)

        return GenerationMetrics(
            tokensGenerated: tokenCount,
            promptTokens: apiMessages.count * 24,
            tokensPerSecond: tokenCount > 0 ? Double(tokenCount) / genDur : 0,
            timeToFirstTokenSec: max(0, ttft),
            totalDurationSec: totalDur,
            modelName: "LM Link • \(modelID)"
        )
    }

    private func normalizeBaseURL(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasSuffix("/") {
            cleaned.removeLast()
        }
        if !cleaned.lowercased().hasPrefix("http://") && !cleaned.lowercased().hasPrefix("https://") {
            cleaned = "http://\(cleaned)"
        }
        return cleaned
    }
}
