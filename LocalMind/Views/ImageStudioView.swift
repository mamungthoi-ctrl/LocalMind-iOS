import SwiftUI
import UIKit

/// Dedicated AI Image Generation Studio ("Phòng tranh AI — Open Generative AI Studio"):
/// - Integrated model catalog from `Open-Generative-AI-main`:
///   `FLUX.1-Dev 28-Step Portrait Pro`, `FLUX.1-Schnell`, `Realistic Vision v5.1`, `Z-Image Turbo 6B`, `Z-Image Base`, `DreamShaper 8`, `Anything v5`, `SDXL Base 1.0`, `Midjourney v7`, `Google Imagen 4`, `Qwen-Image 20B`
/// - Cinema Camera & Lens Rig from `Open-Generative-AI-main/src/lib/promptUtils.js` (`CAMERA_MAP`, `LENS_MAP`, `85mm f/1.4 Portrait Bokeh`)
/// - One-tap Enhance Tags (`ENHANCE_TAGS`) & Advanced Parameters (`Negative Prompt`, `Steps`, `Guidance Scale`, `Seed`, `MuAPI Key`)
struct ImageStudioView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var imageGenerator: ImageGeneratorService
    @Environment(\.dismiss) private var dismiss

    @State private var promptText: String = ""
    @State private var showCinemaCameraRig: Bool = true
    @State private var showAdvancedParams: Bool = false
    @State private var latestPreviewImage: UIImage?
    @State private var latestGeneratedItem: GeneratedImageItem?
    @State private var errorText: String?
    @State private var savedToast: Bool = false
    @State private var selectedGalleryItem: GeneratedImageItem?

    private let samplePrompts = [
        "Chân dung cô gái Việt Nam mặc áo dài trắng truyền thống đứng dưới nắng chiều hoàng hôn, nụ cười dịu dàng, ánh sáng điện ảnh",
        "Chân dung nam doanh nhân lịch lãm trong quán cà phê sang trọng tại Paris, ống kính 85mm f/1.4 xóa phông mịn",
        "Phi hành gia mèo đứng trên sao Hỏa ngắm dải ngân hà neon cyberpunk",
        "Thành phố tương lai bên bờ biển lúc hoàng hôn rực rỡ, phong cách Anime Ghibli"
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.04, blue: 0.06)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 1. Open-Generative-AI Model Selector Card
                        openGenModelPickerCard

                        // 2. Prompt Input & One-Tap Enhance Tags (`ENHANCE_TAGS`)
                        promptInputSection

                        // 3. Cinema Camera & Portrait Lens Rig (`buildNanoBananaPrompt`)
                        cinemaCameraRigSection

                        // 4. Style & Aspect Ratio Selectors
                        styleSelectorSection
                        aspectAndEngineSection

                        // 5. Advanced Controls (`Negative Prompt`, `Steps`, `Guidance Scale`, `Seed`, `MuAPI Key`)
                        advancedControlsSection

                        // 6. Generate Button
                        generateActionButton

                        if let err = errorText {
                            Text("⚠️ \(err)")
                                .font(.caption)
                                .foregroundColor(.orange)
                                .padding(.horizontal, 8)
                        }

                        // 7. Latest Generated Preview Card
                        if let preview = latestPreviewImage, let item = latestGeneratedItem {
                            latestResultCard(image: preview, item: item)
                        }

                        // 8. Generated Gallery Grid
                        if !imageGenerator.gallery.isEmpty {
                            gallerySection
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Open Generative AI Studio")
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

    // MARK: - 1. Open-Generative-AI Model Picker

    private var openGenModelPickerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Mô hình Tạo ảnh (Open Generative AI)", systemImage: "cpu.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(red: 0.85, green: 0.65, blue: 1.0))
                Spacer()
                Text("\(imageGenerator.inferenceSteps) steps • CFG \(String(format: "%.1f", imageGenerator.guidanceScale))")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundColor(.white.opacity(0.5))
            }

            Menu {
                ForEach(OpenGenImageModel.allCases) { model in
                    Button {
                        imageGenerator.selectedModel = model
                        imageGenerator.inferenceSteps = model.defaultSteps
                        imageGenerator.guidanceScale = model.defaultGuidance
                    } label: {
                        HStack {
                            Text(model.rawValue)
                            if imageGenerator.selectedModel == model {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(imageGenerator.selectedModel.rawValue)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text("Tối ưu giải phẫu khuôn mặt, mắt, làn da & ánh sáng điện ảnh")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.purple)
                }
                .padding(13)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.purple.opacity(0.45), lineWidth: 0.9)
                )
            }
        }
        .padding(15)
        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - 2. Prompt Input & One-Tap Enhance Tags (`ENHANCE_TAGS`)

    private var promptInputSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Mô tả bức ảnh (Tiếng Việt hoặc Tiếng Anh)", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)

                Spacer()

                Button {
                    if let random = samplePrompts.randomElement() {
                        promptText = random
                    }
                } label: {
                    Label("Mẫu chân dung", systemImage: "dice.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.85, green: 0.65, blue: 1.0))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.purple.opacity(0.2))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            TextField("Ví dụ: Chân dung cô gái Việt Nam mặc áo dài dưới nắng hoàng hôn...", text: $promptText, axis: .vertical)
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

            // One-tap Enhance Tags ported from `Open-Generative-AI-main/src/lib/promptUtils.js`
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(OpenGenEnhanceTag.allTags) { tag in
                        Button {
                            if promptText.isEmpty {
                                promptText = tag.labelVi
                            } else if !promptText.contains(tag.labelVi) {
                                promptText += ", \(tag.labelVi)"
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 10))
                                Text(tag.labelVi)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: - 3. Cinema Camera & Portrait Lens Rig (`Open-Generative-AI promptUtils.js`)

    private var cinemaCameraRigSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    showCinemaCameraRig.toggle()
                }
            } label: {
                HStack {
                    Label("Ống kính Chân dung & Máy ảnh Điện ảnh (Cinema Rig)", systemImage: "camera.aperture")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.cyan)
                    Spacer()
                    Text("\(imageGenerator.selectedFocalLength.rawValue)mm • \(imageGenerator.selectedAperture.rawValue)")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.55))
                    Image(systemName: showCinemaCameraRig ? "chevron.up" : "chevron.down")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .buttonStyle(.plain)

            if showCinemaCameraRig {
                VStack(spacing: 10) {
                    HStack {
                        Text("Máy ảnh")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                        Picker("Máy ảnh", selection: $imageGenerator.selectedCamera) {
                            ForEach(CinemaCameraBody.allCases) { cam in
                                Text(cam.rawValue).tag(cam)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.cyan)
                    }

                    Divider().background(Color.white.opacity(0.08))

                    HStack {
                        Text("Ống kính (Lens)")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                        Picker("Ống kính", selection: $imageGenerator.selectedLens) {
                            ForEach(CinemaLensType.allCases) { lens in
                                Text(lens.rawValue).tag(lens)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.cyan)
                    }

                    Divider().background(Color.white.opacity(0.08))

                    HStack {
                        Text("Tiêu cự & Khẩu độ")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                        Picker("Tiêu cự", selection: $imageGenerator.selectedFocalLength) {
                            ForEach(CinemaFocalLength.allCases) { fl in
                                Text(fl.label).tag(fl)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.cyan)

                        Picker("Khẩu độ", selection: $imageGenerator.selectedAperture) {
                            ForEach(CinemaAperture.allCases) { ap in
                                Text(ap.rawValue).tag(ap)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.cyan)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(15)
        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - 4. Style & Aspect Ratio Selectors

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
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ImageAspectRatio.allCases) { ratio in
                        let isSelected = imageGenerator.selectedAspectRatio == ratio
                        Button {
                            imageGenerator.selectedAspectRatio = ratio
                        } label: {
                            Text(ratio.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(isSelected ? .white : .white.opacity(0.65))
                                .padding(.horizontal, 14)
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
            }

            HStack {
                Label("Nguồn kết xuất", systemImage: "server.rack")
                    .font(.system(size: 13, weight: .medium))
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

    // MARK: - 5. Advanced Parameters (`Open-Generative-AI ImageStudio.js`)

    private var advancedControlsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    showAdvancedParams.toggle()
                }
            } label: {
                HStack {
                    Label("Tham số nâng cao (Negative Prompt, Steps, CFG, MuAPI)", systemImage: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                    Image(systemName: showAdvancedParams ? "chevron.up" : "chevron.down")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .buttonStyle(.plain)

            if showAdvancedParams {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Negative Prompt (Chống lỗi khuôn mặt, mắt, bàn tay)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white.opacity(0.6))

                    TextField("Negative prompt...", text: $imageGenerator.negativePrompt, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(Color.black.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack {
                        Text("Số bước lấy mẫu (Steps): \(imageGenerator.inferenceSteps)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white.opacity(0.8))
                        Spacer()
                        Stepper("", value: $imageGenerator.inferenceSteps, in: 4...50, step: 2)
                            .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Guidance Scale (CFG)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white.opacity(0.8))
                            Spacer()
                            Text(String(format: "%.1f", imageGenerator.guidanceScale))
                                .font(.caption.monospacedDigit().bold())
                                .foregroundColor(.purple)
                        }
                        Slider(value: $imageGenerator.guidanceScale, in: 1.0...12.0, step: 0.5)
                            .tint(.purple)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("MuAPI Key (Tùy chọn — dùng cho Midjourney v7 / Imagen 4 trên muapi.ai)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white.opacity(0.6))
                        SecureField("Nhập x-api-key từ muapi.ai (để trống nếu dùng FLUX.1 miễn phí)", text: $imageGenerator.muapiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 13))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.black.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(15)
        .background(Color(red: 0.11, green: 0.11, blue: 0.14))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - 6. Generate Button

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
                    Text("Tạo ảnh bằng \(imageGenerator.selectedModel.shortBadge)")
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
                                Text(item.engineUsed)
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.65))
                                    .lineLimit(1)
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

    private func startStudioGeneration() {
        let prompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (samplePrompts.first ?? "Chân dung nghệ thuật ánh sáng điện ảnh 85mm f/1.4")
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
