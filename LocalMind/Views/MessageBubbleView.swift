import SwiftUI
import UIKit

/// Renders a single user or assistant chat bubble with Markdown formatting,
/// dedicated syntax-styled code blocks with 1-tap Copy, and tok/s metrics.
struct MessageBubbleView: View {
    let message: ChatMessage
    let isStreamingThisMessage: Bool

    @State private var copiedWholeMessage = false

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if isUser {
                Spacer(minLength: 44)
            } else {
                assistantAvatar
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
                if isUser {
                    Text(message.content)
                        .font(.body)
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(
                                colors: [Color.accentColor, Color.accentColor.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .textSelection(.enabled)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        if message.content.isEmpty && isStreamingThisMessage {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("Đang suy nghĩ offline...")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 4)
                        } else {
                            MarkdownContentView(text: message.content)
                                .textSelection(.enabled)
                        }

                        if !message.content.isEmpty && !isStreamingThisMessage {
                            assistantFooter
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }

            if !isUser {
                Spacer(minLength: 24)
            }
        }
    }

    private var assistantAvatar: some View {
        ZStack {
            Circle()
                .fill(Color.accentColor.opacity(0.16))
                .frame(width: 30, height: 30)
            Image(systemName: "cpu")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.accentColor)
        }
        .padding(.top, 2)
    }

    private var assistantFooter: some View {
        HStack(spacing: 8) {
            if let metrics = message.metrics, metrics.tokensGenerated > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                    Text(String(format: "%.1f tok/s", metrics.tokensPerSecond))
                        .fontWeight(.semibold)
                    Text("• \(metrics.tokensGenerated) tok")
                    Text(String(format: "• %.1fs", metrics.totalDurationSec))
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            }

            Spacer(minLength: 4)

            Button {
                UIPasteboard.general.string = message.content
                copiedWholeMessage = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    copiedWholeMessage = false
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: copiedWholeMessage ? "checkmark" : "doc.on.doc")
                    Text(copiedWholeMessage ? "Đã chép" : "Chép")
                }
                .font(.caption2)
                .foregroundColor(copiedWholeMessage ? .green : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(.tertiarySystemFill))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }
}

// MARK: - Lightweight Markdown & Code Block Parser (iOS 16+ Native)

private enum ContentBlock: Identifiable {
    case markdown(id: Int, text: String)
    case code(id: Int, language: String, code: String)

    var id: Int {
        switch self {
        case .markdown(let id, _): return id
        case .code(let id, _, _): return id
        }
    }
}

struct MarkdownContentView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(parseBlocks(text)) { block in
                switch block {
                case .markdown(_, let segment):
                    markdownText(segment)
                        .font(.body)
                        .foregroundColor(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                case .code(_, let language, let code):
                    CodeBlockCard(language: language, code: code)
                }
            }
        }
    }

    @ViewBuilder
    private func markdownText(_ raw: String) -> some View {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            Text(attributed)
        } else {
            Text(raw)
        }
    }

    private func parseBlocks(_ input: String) -> [ContentBlock] {
        var blocks: [ContentBlock] = []
        let lines = input.components(separatedBy: "\n")
        var currentTextLines: [String] = []
        var currentCodeLines: [String] = []
        var inCodeBlock = false
        var codeLang = ""
        var nextID = 0

        func flushText() {
            let joined = currentTextLines.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !joined.isEmpty {
                blocks.append(.markdown(id: nextID, text: joined))
                nextID += 1
            }
            currentTextLines.removeAll()
        }

        func flushCode() {
            let joined = currentCodeLines.joined(separator: "\n")
            blocks.append(.code(id: nextID, language: codeLang, code: joined))
            nextID += 1
            currentCodeLines.removeAll()
            codeLang = ""
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    flushCode()
                    inCodeBlock = false
                } else {
                    flushText()
                    inCodeBlock = true
                    codeLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
            } else if inCodeBlock {
                currentCodeLines.append(line)
            } else {
                currentTextLines.append(line)
            }
        }

        if inCodeBlock {
            flushCode()
        } else {
            flushText()
        }

        return blocks
    }
}

private struct CodeBlockCard: View {
    let language: String
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language.lowercased())
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundColor(.gray)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copied = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Đã chép" : "Copy")
                    }
                    .font(.caption2)
                    .foregroundColor(copied ? .green : .white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.85))

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundColor(Color(white: 0.93))
                    .padding(10)
            }
            .background(Color(red: 0.11, green: 0.12, blue: 0.15))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}
