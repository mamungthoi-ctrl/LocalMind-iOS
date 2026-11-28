import SwiftUI
import UIKit

/// Renders a single user or assistant chat bubble with:
/// - Collapsible `<think>...</think>` reasoning process card ("💡 Quá trình suy luận")
/// - Attached user photos & document cards
/// - Generated AI Image cards with Fullscreen Zoom, Save to Photos, Share, and Regenerate
/// - Markdown formatting + syntax-styled Code blocks with 1-tap Copy + tok/s metrics
struct MessageBubbleView: View {
    let message: ChatMessage
    let isStreamingThisMessage: Bool
    var onRegenerateImage: ((String) -> Void)? = nil

    @State private var copiedWholeMessage = false
    @State private var isThinkingExpanded = false
    @State private var fullscreenImage: UIImage?
    @State private var savedPhotoToast = false

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if isUser {
                Spacer(minLength: 42)
            } else {
                assistantAvatar
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 8) {
                // Render attached images or documents on user message
                if isUser && !message.attachments.isEmpty {
                    userAttachmentsView
                }

                if isUser {
                    Text(message.content)
                        .font(.system(size: 15))
                        .foregroundColor(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 11)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.50, green: 0.24, blue: 0.84),
                                    Color(red: 0.36, green: 0.16, blue: 0.64)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .textSelection(.enabled)
                } else {
                    assistantBubbleContent
                }
            }

            if !isUser {
                Spacer(minLength: 18)
            }
        }
        .sheet(item: Binding(
            get: { fullscreenImage.map { IdentifiableImage(image: $0) } },
            set: { if $0 == nil { fullscreenImage = nil } }
        )) { item in
            FullscreenImageViewer(image: item.image)
        }
    }

    // MARK: - Assistant Content (Thinking + Generated Images + Markdown + Metrics)

    private var assistantBubbleContent: some View {
        let parsed = message.parsedThinkingAndAnswer

        return VStack(alignment: .leading, spacing: 10) {
            // 1. Thinking Block (`<think>...</think>`)
            if let thinkingText = parsed.thinking {
                thinkingAccordionCard(
                    thinkingText: thinkingText,
                    isCurrentlyThinking: parsed.isCurrentlyThinking && isStreamingThisMessage
                )
            }

            // 2. Generated AI Images attached to this assistant message
            let genImages = message.attachments.filter { $0.kind == .generatedImage || $0.kind == .image }
            if !genImages.isEmpty {
                ForEach(genImages) { att in
                    generatedImageCard(att)
                }
            }

            // 3. Main Answer or Streaming Indicator
            if parsed.answer.isEmpty && isStreamingThisMessage && !parsed.isCurrentlyThinking {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(.purple)
                    Text("Đang suy nghĩ...")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.65))
                }
                .padding(.vertical, 4)
            } else if !parsed.answer.isEmpty {
                MarkdownContentView(text: parsed.answer)
                    .textSelection(.enabled)
            }

            // 4. Footer Metrics & Copy button
            if !message.content.isEmpty && !isStreamingThisMessage {
                assistantFooter
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(red: 0.11, green: 0.11, blue: 0.15).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
        )
    }

    // MARK: - Collapsible Thinking Accordion (`💡 Suy luận`)

    private func thinkingAccordionCard(thinkingText: String, isCurrentlyThinking: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    isThinkingExpanded.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    if isCurrentlyThinking {
                        ProgressView()
                            .scaleEffect(0.7)
                            .tint(Color(red: 0.78, green: 0.52, blue: 1.0))
                    } else {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(red: 0.78, green: 0.52, blue: 1.0))
                    }

                    Text(isCurrentlyThinking ? "Đang suy luận sâu..." : "Quá trình suy luận")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.82, green: 0.65, blue: 1.0))

                    Spacer()

                    Image(systemName: isThinkingExpanded || isCurrentlyThinking ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.45))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.purple.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            if isThinkingExpanded || isCurrentlyThinking {
                Text(thinkingText)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.72))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.26))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    // MARK: - User Attachments View

    private var userAttachmentsView: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(message.attachments) { att in
                if att.kind == .image, let img = UIImage(contentsOfFile: att.fileURL.path) {
                    Button {
                        fullscreenImage = img
                    } label: {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: 220, maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.fill")
                            .foregroundColor(.cyan)
                        Text(att.fileName)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    // MARK: - Generated AI Image Card

    private func generatedImageCard(_ att: MessageAttachment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let uiImage = UIImage(contentsOfFile: att.fileURL.path) {
                Button {
                    fullscreenImage = uiImage
                } label: {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    Button {
                        UIImageWriteToSavedPhotosAlbum(uiImage, nil, nil, nil)
                        savedPhotoToast = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            savedPhotoToast = false
                        }
                    } label: {
                        Label(savedPhotoToast ? "Đã lưu vào Ảnh" : "Lưu ảnh", systemImage: savedPhotoToast ? "checkmark.circle.fill" : "square.and.arrow.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(savedPhotoToast ? .green : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    ShareLink(item: att.fileURL) {
                        Label("Chia sẻ", systemImage: "square.and.arrow.up")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    if let onRegen = onRegenerateImage {
                        Button {
                            onRegen(att.fileName)
                        } label: {
                            Label("Phóng to", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.purple)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.purple.opacity(0.16))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded {
                            fullscreenImage = uiImage
                        })
                    }
                }
            }
        }
    }

    private var assistantAvatar: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.56, green: 0.28, blue: 0.92),
                            Color(red: 0.32, green: 0.14, blue: 0.62)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 30, height: 30)
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
        }
        .padding(.top, 2)
    }

    private var assistantFooter: some View {
        HStack(spacing: 8) {
            if let metrics = message.metrics, metrics.tokensGenerated > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10))
                        .foregroundColor(Color(red: 0.80, green: 0.58, blue: 1.0))
                    Text(String(format: "%.1f tok/s", metrics.tokensPerSecond))
                        .fontWeight(.semibold)
                    Text("• \(metrics.tokensGenerated) tok")
                    Text(String(format: "• %.1fs", metrics.totalDurationSec))
                }
                .font(.caption2)
                .foregroundColor(.white.opacity(0.48))
            }

            Spacer(minLength: 4)

            Button {
                UIPasteboard.general.string = message.parsedThinkingAndAnswer.answer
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
                .foregroundColor(copiedWholeMessage ? .green : .white.opacity(0.6))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }
}

// MARK: - Fullscreen Image Viewer

private struct IdentifiableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct FullscreenImageViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var saved = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = max(1.0, min(value, 4.0))
                            }
                            .onEnded { _ in
                                withAnimation(.spring()) {
                                    if scale < 1.1 { scale = 1.0 }
                                }
                            }
                    )
            }
            .navigationTitle("Xem ảnh AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") { dismiss() }
                        .foregroundColor(.white)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                        saved = true
                    } label: {
                        Label(saved ? "Đã lưu" : "Lưu vào Ảnh", systemImage: saved ? "checkmark.circle.fill" : "square.and.arrow.down")
                    }
                    .foregroundColor(saved ? .green : .white)
                }
            }
        }
        .preferredColorScheme(.dark)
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
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.94))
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
            .background(Color(red: 0.07, green: 0.08, blue: 0.11))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}
