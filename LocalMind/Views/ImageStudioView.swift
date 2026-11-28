import SwiftUI
import UIKit

/// Dedicated AI Image Generation Studio ("Phòng tranh AI"):
/// - Supports Vietnamese & English prompts with 1-tap Prompt Magic expansion
/// - 8 artistic styles (Photorealistic 8K, Anime/Ghibli, Cyberpunk Neon, 3D Digital Art, Oil Painting, Watercolor, Pixel Art)
/// - 4 aspect ratios (1:1, 9:16, 16:9, 4:3)
/// - Hybrid multi-engine (Flux AI + LM Link GPU + 100% Offline Apple Metal Procedural Art)
/// - Persistent Gallery with Fullscreen preview, Save to Photos, Share, and Send to Chat
struct ImageStudioView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var imageGenerator: ImageGeneratorService
    @Environment(\.dismiss) private var dismiss

    @State private var promptText: String = ""
    @State private var latestPreviewImage: UIImage?
    @State private var latestGeneratedItem: GeneratedImageItem?
    @State private var errorText: String?
    @State private var savedToast: Bool = false
    @State private var selectedGalleryItem: GeneratedImageItem?

    private let samplePrompts = [
        "Phi hành gia mèo đứng trên sao Hỏa ngắm dải ngân hà neon cyberpunk",
        "Thành phố tương lai bên bờ biển lúc hoàng hôn rực rỡ, phong cách Anime Ghibli",
        "Rồng thần phát sáng bay qua đỉnh núi tuyết dưới bầu trời đầy sao",
        "Quán cà phê ấm cúng dưới cơn mưa đêm Tokyo, ánh đèn neon phản chiếu mặt đường"
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.07)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // 1. Prompt Input Card
                        promptInputSection

                        // 2. Style Selector Strip
                        styleSelectorSection

                        // 3. Aspect Ratio & Engine Picker
                        aspectAndEngineSection

                        // 4. Generate Button
                        generateActionButton

                        if let err = errorText {
                            Text("⚠️ \(err)")
                                .font(.caption)
                                .foregroundColor(.orange)
                                .padding(.horizontal, 8)
                        }

                        // 5. Latest Generated Preview Card
                        if let preview = latestPreviewImage, let item = latestGeneratedItem {
                            latestResultCard(image: preview, item: item)
                        }

                        // 6. Generated Gallery Grid
                        if !imageGenerator.gallery.isEmpty {
                            gallerySection
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Phòng tranh AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                }
            }
            .sheet(item: $selectedGalleryItem) { item in
                if let img = UIImage(contentsOfFile: item.fileURL.path) {
                    FullscreenImageViewer(image: img)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var promptInputSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Mô tả bức ảnh (Prompt)", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)

                Spacer()

                Button {
                    if let random = samplePrompts.randomElement() {
                        promptText = random
                    }
                } label: {
                    Label("Gợi ý ngẫu nhiên", systemImage: "dice.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.85, green: 0.65, blue: 1.0))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.purple.opacity(0.2))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            TextField("Ví dụ: Một chú mèo phi hành gia trên sao Hỏa...", text: $promptText, axis: .vertical)
                .lineLimit(3...6)
                .font(.system(size: 15))
                .foregroundColor(.white)
                .padding(12)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                )
        }
        .padding(16)
        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var styleSelectorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Phong cách nghệ thuật")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white.opacity(0.7))
                .padding(.horizontal, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ImageGenStyle.allCases) { style in
                        let isSelected = imageGenerator.selectedStyle == style
                        Button {
                            imageGenerator.selectedStyle = style
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: style.icon)
                                    .font(.system(size: 13, weight: .semibold))
                                Text(style.rawValue)
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundColor(isSelected ? .white : .white.opacity(0.75))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                isSelected
                                    ? LinearGradient(colors: [.purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
                                    : LinearGradient(colors: [Color(red: 0.12, green: 0.12, blue: 0.16), Color(red: 0.12, green: 0.12, blue: 0.16)], startPoint: .top, endPoint: .bottom)
                            )
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(isSelected ? 0.35 : 0.08), lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var aspectAndEngineSection: some View {
        VStack(spacing: 12) {
            // Aspect Ratio Selector
            HStack(spacing: 8) {
                ForEach(ImageAspectRatio.allCases) { ratio in
                    let isSelected = imageGenerator.selectedAspectRatio == ratio
                    Button {
                        imageGenerator.selectedAspectRatio = ratio
                    } label: {
                        Text(ratio.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(isSelected ? .white : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(isSelected ? Color.purple.opacity(0.45) : Color(red: 0.11, green: 0.11, blue: 0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? Color.purple : Color.white.opacity(0.08), lineWidth: 0.9)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Engine Mode Picker
            HStack {
                Label("Nguồn kết xuất", systemImage: "cpu")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Picker("Engine", selection: $imageGenerator.selectedEngine) {
                    ForEach(ImageGenEngineMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .tint(Color(red: 0.85, green: 0.65, blue: 1.0))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(red: 0.11, green: 0.11, blue: 0.14))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var generateActionButton: some View {
        Button {
            startStudioGeneration()
        } label: {
            HStack(spacing: 10) {
                if imageGenerator.isGeneratingImage {
                    ProgressView()
                        .tint(.white)
                    Text(imageGenerator.statusText.isEmpty ? "Đang vẽ tranh AI..." : imageGenerator.statusText)
                        .font(.system(size: 15, weight: .bold))
                } else {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 17, weight: .bold))
                    Text("Tạo ảnh AI ngay")
                        .font(.system(size: 16, weight: .bold))
                }
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.58, green: 0.24, blue: 0.94),
                        Color(red: 0.88, green: 0.24, blue: 0.62)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .purple.opacity(0.35), radius: 14, x: 0, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(imageGenerator.isGeneratingImage)
    }

    private func latestResultCard(image: UIImage, item: GeneratedImageItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Tác phẩm vừa tạo", systemImage: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text(item.engineUsed)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.purple)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.purple.opacity(0.18))
                    .clipShape(Capsule())
            }

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .onTapGesture {
                    selectedGalleryItem = item
                }

            HStack(spacing: 10) {
                Button {
                    UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                    savedToast = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        savedToast = false
                    }
                } label: {
                    Label(savedToast ? "Đã lưu vào Ảnh" : "Lưu vào Ảnh", systemImage: savedToast ? "checkmark.circle.fill" : "square.and.arrow.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(savedToast ? .green : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                ShareLink(item: item.fileURL) {
                    Label("Chia sẻ", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    dismiss()
                    viewModel.generateImageInChat(
                        prompt: item.prompt,
                        style: imageGenerator.selectedStyle,
                        aspectRatio: imageGenerator.selectedAspectRatio
                    )
                } label: {
                    Label("Đưa vào Chat", systemImage: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.purple)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.purple.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var gallerySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Thư viện ảnh AI đã tạo (\(imageGenerator.gallery.count))")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button(role: .destructive) {
                    imageGenerator.clearAllGeneratedImages()
                    latestPreviewImage = nil
                    latestGeneratedItem = nil
                } label: {
                    Text("Xóa tất cả")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.red)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(imageGenerator.gallery) { item in
                    if let img = UIImage(contentsOfFile: item.fileURL.path) {
                        ZStack(alignment: .bottomLeading) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 165)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .onTapGesture {
                                    selectedGalleryItem = item
                                }

                            LinearGradient(
                                colors: [.clear, .black.opacity(0.78)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .allowsHitTesting(false)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.prompt)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(item.style)
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.65))
                            }
                            .padding(10)
                            .allowsHitTesting(false)
                        }
                        .contextMenu {
                            Button {
                                UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                            } label: {
                                Label("Lưu vào Thư viện Ảnh", systemImage: "square.and.arrow.down")
                            }

                            Button(role: .destructive) {
                                imageGenerator.deleteImage(item)
                            } label: {
                                Label("Xóa ảnh", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func startStudioGeneration() {
        let prompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (samplePrompts.randomElement() ?? "Phong cảnh vũ trụ cyberpunk")
            : promptText.trimmingCharacters(in: .whitespacesAndNewlines)

        if promptText.isEmpty {
            promptText = prompt
        }
        errorText = nil

        Task {
            do {
                let res = try await imageGenerator.generateImage(
                    prompt: prompt,
                    lmLinkConfig: viewModel.store.lmLinkConfig
                )
                await MainActor.run {
                    self.latestPreviewImage = res.image
                    self.latestGeneratedItem = res.item
                }
            } catch {
                await MainActor.run {
                    self.errorText = error.localizedDescription
                }
            }
        }
    }
}
