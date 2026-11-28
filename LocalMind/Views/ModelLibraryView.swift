import SwiftUI
import UniformTypeIdentifiers

/// Redesigned "Quản lý mô hình" (`管理模型`) matching the 3 uploaded screenshots & video (00:14 - 00:22).
struct ModelLibraryView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var modelManager: ModelManager
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var showCustomURLAlert = false
    @State private var showDeleteAllConfirmation = false
    @State private var customURLText = ""
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.06)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Top Introductory Text (matching video 00:14)
                        Text("Mô hình chạy trực tiếp trên thiết bị có nhiều kích thước, tính theo hàng tỷ tham số (như 0.6B, 1B, 2B, 3B). Mô hình lớn hơn thường thông minh hơn nhưng cần nhiều RAM hơn. Hãy chọn mô hình cân bằng giữa tốc độ và chất lượng phù hợp với iPhone của bạn.")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.55))
                            .lineSpacing(3)
                            .padding(.horizontal, 4)

                        // Active download banner if a download is in progress
                        if let dl = modelManager.activeDownload {
                            activeDownloadBanner(dl)
                        }

                        // Error Banner if any
                        if let err = modelManager.errorMessage ?? importError {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                Text(err)
                                    .font(.caption)
                                    .foregroundColor(.white)
                                Spacer()
                                Button {
                                    modelManager.errorMessage = nil
                                    importError = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption.bold())
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                            .padding(12)
                            .background(Color.orange.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        // Installed Local Models Quick Bar (if user imported custom GGUF or downloaded models)
                        if !modelManager.localModels.isEmpty {
                            installedModelsQuickCard
                        }

                        // Section Header: "Tuyển chọn" ("精选")
                        Text("Tuyển chọn")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.6))
                            .padding(.horizontal, 4)

                        // Featured Model Families Container Card (matching the 3 screenshots!)
                        VStack(spacing: 0) {
                            let families = ModelFamily.featuredFamilies
                            ForEach(Array(families.enumerated()), id: \.element.id) { index, family in
                                NavigationLink {
                                    ModelFamilyDetailView(
                                        family: family,
                                        viewModel: viewModel,
                                        modelManager: modelManager
                                    )
                                } label: {
                                    ModelFamilyCardRow(
                                        family: family,
                                        downloadedCount: modelManager.downloadedCount(for: family),
                                        isActiveFamily: modelManager.isFamilyActive(family, loadedModel: viewModel.loadedModel)
                                    )
                                }
                                .buttonStyle(.plain)

                                if index < families.count - 1 {
                                    Divider()
                                        .background(Color.white.opacity(0.10))
                                        .padding(.horizontal, 18)
                                }
                            }
                        }
                        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color.white.opacity(0.07), lineWidth: 0.8)
                        )

                        // Legacy Models Row ("旧版模型" / "Mô hình phiên bản cũ")
                        VStack(alignment: .leading, spacing: 8) {
                            if let legacyFamily = ModelFamily.legacyFamilies.first {
                                NavigationLink {
                                    ModelFamilyDetailView(
                                        family: legacyFamily,
                                        viewModel: viewModel,
                                        modelManager: modelManager
                                    )
                                } label: {
                                    pillNavigationRow(icon: "archivebox", title: "Mô hình phiên bản cũ")
                                }
                                .buttonStyle(.plain)
                            }
                            Text("Mô hình phiên bản cũ là các bản phát hành trước đây. So với các mô hình thế hệ mới, tính năng hoặc hiệu suất có thể giới hạn hơn.")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.45))
                                .padding(.horizontal, 12)
                        }

                        // Experimental Models Row ("实验性模型" / "Mô hình thử nghiệm")
                        VStack(alignment: .leading, spacing: 8) {
                            if let expFamily = ModelFamily.experimentalFamilies.first {
                                NavigationLink {
                                    ModelFamilyDetailView(
                                        family: expFamily,
                                        viewModel: viewModel,
                                        modelManager: modelManager
                                    )
                                } label: {
                                    pillNavigationRow(icon: "flask", title: "Mô hình thử nghiệm")
                                }
                                .buttonStyle(.plain)
                            }
                            Text("Mô hình thử nghiệm (như DeepSeek R1 Distill) tập trung vào suy luận chuỗi tư duy sâu nhưng có thể tốn nhiều bộ nhớ hơn.")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.45))
                                .padding(.horizontal, 12)
                        }

                        // Custom Import & Direct URL Download Pill Buttons
                        VStack(spacing: 10) {
                            Button {
                                showFileImporter = true
                            } label: {
                                pillNavigationRow(icon: "folder.badge.plus", title: "Nhập tệp .gguf từ ứng dụng Tệp (Files)")
                            }
                            .buttonStyle(.plain)

                            Button {
                                showCustomURLAlert = true
                            } label: {
                                pillNavigationRow(icon: "link.badge.plus", title: "Tải mô hình từ đường dẫn URL Hugging Face")
                            }
                            .buttonStyle(.plain)
                        }

                        // Used Storage Pill ("已用存储")
                        HStack {
                            Text("Dung lượng đã dùng")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                            Spacer()
                            Text(modelManager.formattedTotalStorage)
                                .font(.system(size: 16, weight: .regular))
                                .foregroundColor(.white.opacity(0.55))
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                        // Delete All Models Pill ("删除所有模型")
                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                showDeleteAllConfirmation = true
                            } label: {
                                HStack {
                                    Text("Xóa tất cả mô hình")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(Color(red: 0.96, green: 0.26, blue: 0.32))
                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 16)
                                .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(modelManager.localModels.isEmpty)

                            Text("Các mô hình AI trên thiết bị có thể tạo ra câu trả lời chưa chính xác. Vui lòng kiểm chứng thông tin quan trọng.\n\nMô hình được cung cấp bởi huggingface.co.")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.45))
                                .lineSpacing(3)
                                .padding(.horizontal, 12)
                                .padding(.bottom, 24)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }
            }
            .navigationTitle("Quản lý mô hình")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.data, .item],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let first = urls.first {
                        do {
                            let imported = try modelManager.importModel(from: first)
                            importError = nil
                            viewModel.loadModel(imported)
                        } catch {
                            importError = error.localizedDescription
                        }
                    }
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
            .alert("Tải GGUF từ URL trực tiếp", isPresented: $showCustomURLAlert) {
                TextField("https://huggingface.co/.../model.gguf", text: $customURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Hủy", role: .cancel) { customURLText = "" }
                Button("Tải xuống") {
                    if let url = URL(string: customURLText.trimmingCharacters(in: .whitespacesAndNewlines)),
                       url.scheme == "https" || url.scheme == "http" {
                        modelManager.startCustomDownload(url: url)
                    } else {
                        importError = "URL không hợp lệ. Hãy nhập link trực tiếp tới file .gguf (https://...)."
                    }
                    customURLText = ""
                }
            } message: {
                Text("Dán đường dẫn trực tiếp (resolve/main/...gguf) từ Hugging Face.")
            }
            .confirmationDialog(
                "Bạn có chắc chắn muốn xóa toàn bộ mô hình GGUF đã tải trên iPhone để giải phóng bộ nhớ?",
                isPresented: $showDeleteAllConfirmation,
                titleVisibility: .visible
            ) {
                Button("Xóa tất cả mô hình", role: .destructive) {
                    viewModel.unloadModel()
                    modelManager.deleteAllModels()
                }
                Button("Hủy", role: .cancel) {}
            }
            .onAppear {
                modelManager.refreshLocalModels()
                viewModel.refreshMemory()
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Subviews

    private var installedModelsQuickCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Đã tải trên máy (\(modelManager.localModels.count))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Text("RAM trống: \(viewModel.memorySnapshot.formattedAvailable)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.green)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(modelManager.localModels.enumerated()), id: \.element.id) { idx, file in
                    let isLoaded = viewModel.loadedModel?.url == file.url && !viewModel.useLMLinkActive
                    HStack(spacing: 12) {
                        Image(systemName: isLoaded ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(isLoaded ? .green : .white.opacity(0.35))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(file.name) (\(file.paramTag))")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                            Text("\(file.formattedSize) • \(file.fileName)")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        }

                        Spacer()

                        if !isLoaded {
                            Button("Dùng") {
                                viewModel.loadModel(file)
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.purple.opacity(0.65))
                            .clipShape(Capsule())
                        }

                        Button {
                            if isLoaded { viewModel.unloadModel() }
                            modelManager.deleteModel(file)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 14))
                                .foregroundColor(.red.opacity(0.85))
                                .padding(6)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    if idx < modelManager.localModels.count - 1 {
                        Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 16)
                    }
                }
            }
            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func activeDownloadBanner(_ dl: ActiveDownloadState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Đang tải \(dl.fileName)", systemImage: "arrow.down.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.purple)
                    .lineLimit(1)
                Spacer()
                Button("Hủy") {
                    modelManager.cancelDownload()
                }
                .font(.caption.bold())
                .foregroundColor(.red)
            }

            ProgressView(value: dl.progress)
                .tint(.purple)

            HStack {
                Text(dl.formattedProgress)
                Spacer()
                Text("\(Int((dl.progress * 100).rounded()))%")
                    .monospacedDigit()
            }
            .font(.caption2)
            .foregroundColor(.white.opacity(0.6))
        }
        .padding(14)
        .background(Color(red: 0.13, green: 0.11, blue: 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.purple.opacity(0.4), lineWidth: 0.9)
        )
    }

    private func pillNavigationRow(icon: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
                .frame(width: 24)
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.4))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Model Family Row (Exact Match to the 3 Screenshots!)

struct ModelFamilyCardRow: View {
    let family: ModelFamily
    let downloadedCount: Int
    let isActiveFamily: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                // Header: Brand Icon + Family Title + Optional Green Checkmark
                HStack(spacing: 8) {
                    familyLogoBadge

                    Text(family.name)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)

                    Spacer()

                    if isActiveFamily || downloadedCount > 0 {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.green)
                    }
                }

                // Description Paragraph
                Text(family.description)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.58))
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)

                // Model Count Subtitle ("4个模型 (已下载1个)")
                Text(countText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.48))

                // Colorful Capability Badges Row ("✨ Mới", "💡 Suy luận", "👁️ Thị giác", "💮 Đề xuất", "👑 Tốt nhất")
                if !family.badges.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(family.badges) { badge in
                            CapabilityBadgePill(badge: badge)
                        }
                    }
                    .padding(.top, 2)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.35))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
    }

    private var countText: String {
        let total = family.variants.count
        if downloadedCount > 0 {
            return "\(total) mô hình (Đã tải \(downloadedCount))"
        }
        return "\(total) mô hình"
    }

    private var familyLogoBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(logoColor.opacity(0.22))
                .frame(width: 26, height: 26)
            Image(systemName: family.iconSymbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(logoColor)
        }
    }

    private var logoColor: Color {
        switch family.id {
        case "bonsai": return .white
        case "gemma4": return Color(red: 0.26, green: 0.52, blue: 0.96)
        case "lfm3", "lfm25": return .white
        case "minicpm5": return Color(red: 0.22, green: 0.74, blue: 0.97)
        case "qwen35": return Color(red: 0.52, green: 0.38, blue: 0.98)
        case "ministral3": return Color(red: 0.97, green: 0.45, blue: 0.09)
        case "smollm3": return Color(red: 0.98, green: 0.80, blue: 0.08)
        case "granite4": return Color(red: 0.23, green: 0.51, blue: 0.96)
        default: return .purple
        }
    }
}

// MARK: - Capability Badge Pill (Matching Exact Colors from Screenshots!)

struct CapabilityBadgePill: View {
    let badge: ModelCapabilityBadge

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: badge.iconName)
                .font(.system(size: 11, weight: .bold))
            Text(badge.rawValue)
                .font(.system(size: 12, weight: .bold))
        }
        .foregroundColor(foregroundColor)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(backgroundColor)
        .clipShape(Capsule())
    }

    private var foregroundColor: Color {
        switch badge {
        case .isNew:
            return Color(red: 1.0, green: 0.62, blue: 0.24)
        case .thinking:
            return Color(red: 0.88, green: 0.36, blue: 1.0)
        case .vision:
            return Color(red: 0.98, green: 0.78, blue: 0.20)
        case .recommended, .best:
            return Color(red: 0.22, green: 0.88, blue: 0.48)
        case .imageGen:
            return Color(red: 1.0, green: 0.42, blue: 0.68)
        }
    }

    private var backgroundColor: Color {
        switch badge {
        case .isNew:
            return Color(red: 0.32, green: 0.20, blue: 0.11)
        case .thinking:
            return Color(red: 0.28, green: 0.13, blue: 0.36)
        case .vision:
            return Color(red: 0.30, green: 0.25, blue: 0.11)
        case .recommended, .best:
            return Color(red: 0.11, green: 0.28, blue: 0.18)
        case .imageGen:
            return Color(red: 0.32, green: 0.12, blue: 0.22)
        }
    }
}

// MARK: - Model Family Detail Sheet (Download / Load / Delete Variants)

struct ModelFamilyDetailView: View {
    let family: ModelFamily
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var modelManager: ModelManager

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Family Header Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(family.name)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                            Text("• \(family.provider)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                            Spacer()
                        }

                        Text(family.description)
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.68))
                            .lineSpacing(3)

                        if !family.badges.isEmpty {
                            HStack(spacing: 8) {
                                ForEach(family.badges) { badge in
                                    CapabilityBadgePill(badge: badge)
                                }
                            }
                        }
                    }
                    .padding(18)
                    .background(Color(red: 0.11, green: 0.11, blue: 0.13))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text("Các biến thể mô hình (\(family.variants.count))")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.6))
                        .padding(.horizontal, 4)

                    // Variants Cards
                    ForEach(family.variants) { variant in
                        variantCard(variant)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(family.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func variantCard(_ item: CatalogModel) -> some View {
        let installed = modelManager.isInstalled(item)
        let localFile = modelManager.localFile(for: item)
        let isLoaded = (localFile != nil) && (viewModel.loadedModel?.url == localFile?.url) && !viewModel.useLMLinkActive
        let downloading = modelManager.activeDownload?.modelID == item.id

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(item.name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)

                        Text(item.paramTag)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.purple)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.18))
                            .clipShape(Capsule())
                    }

                    Text(item.subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.6))
                        .lineSpacing(2)
                }

                Spacer()

                if isLoaded {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.green)
                }
            }

            // Metadata Badges
            HStack(spacing: 8) {
                smallPill("\(item.approxSizeMB) MB", color: .blue)
                smallPill(item.ramBadge, color: .purple)
                if item.recommendedFor4GB {
                    smallPill("Chuẩn 4GB RAM", color: .green)
                }
                if item.supportsVietnamese {
                    smallPill("Tiếng Việt", color: .cyan)
                }
            }

            // Download progress bar if downloading
            if downloading, let dl = modelManager.activeDownload {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: dl.progress)
                        .tint(.purple)
                    HStack {
                        Text(dl.formattedProgress)
                        Spacer()
                        Text("\(Int((dl.progress * 100).rounded()))%")
                            .monospacedDigit()
                    }
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.6))
                }
            }

            // Action Buttons
            HStack(spacing: 10) {
                if installed, let local = localFile {
                    Button {
                        if !isLoaded {
                            viewModel.loadModel(local)
                        }
                    } label: {
                        HStack {
                            Image(systemName: isLoaded ? "checkmark" : "bolt.fill")
                            Text(isLoaded ? "Đang sử dụng" : "Chọn làm mô hình chạy")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isLoaded ? Color.green.opacity(0.35) : Color.purple)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoaded || viewModel.isLoadingModel)

                    Button {
                        if isLoaded { viewModel.unloadModel() }
                        modelManager.deleteModel(local)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.red)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.red.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else if downloading {
                    Button {
                        modelManager.cancelDownload()
                    } label: {
                        Text("Hủy tải xuống")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.red.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        modelManager.startDownload(catalogModel: item)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                            Text("Tải xuống (\(item.approxSizeMB) MB)")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(modelManager.activeDownload != nil)
                }
            }
        }
        .padding(16)
        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isLoaded ? Color.green.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private func smallPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }
}
