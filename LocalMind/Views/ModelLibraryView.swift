import SwiftUI
import UniformTypeIdentifiers

struct ModelLibraryView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var modelManager: ModelManager
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var showCustomURLAlert = false
    @State private var customURLText = ""
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            List {
                memoryStatusSection
                installedModelsSection
                curatedCatalogSection
                importSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Quản lý Model GGUF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.semibold)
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
            .onAppear {
                modelManager.refreshLocalModels()
                viewModel.refreshMemory()
            }
        }
    }

    // MARK: - Sections

    private var memoryStatusSection: some View {
        Section {
            let snap = viewModel.memorySnapshot
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("RAM khả dụng cho App", systemImage: "memorychip")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(snap.formattedAvailable)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundColor(memoryColor(snap.healthLevel))
                }

                HStack(spacing: 12) {
                    Text(String(format: "Tổng RAM máy: %.1f GB", snap.physicalGB))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    if let loaded = viewModel.loadedModel {
                        Text("Đang chạy: \(loaded.name)")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.green)
                            .lineLimit(1)
                    } else {
                        Text("Chưa nạp model")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                if snap.isLowMemoryDevice {
                    Text("💡 Tối ưu cho iPhone RAM 4GB: ưu tiên model Q4_K_M ≤ 1.1 GB (như Qwen2.5 0.5B hoặc 1.5B) và giữ Context Length ở 1024 để không bị văng app.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 2)
                }

                if viewModel.loadedModel != nil {
                    Button(role: .destructive) {
                        viewModel.unloadModel()
                    } label: {
                        Label("Gỡ model khỏi RAM để giải phóng bộ nhớ", systemImage: "eject.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Trạng thái bộ nhớ")
        }
    }

    private var installedModelsSection: some View {
        Section {
            if modelManager.localModels.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Chưa có model .gguf nào trên máy")
                        .font(.subheadline.weight(.medium))
                    Text("Hãy tải một model nhẹ ở danh mục bên dưới hoặc nhập file .gguf từ ứng dụng Tệp.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(modelManager.localModels) { file in
                    let isLoaded = viewModel.loadedModel?.url == file.url
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(file.name)
                                    .font(.subheadline.weight(.semibold))
                                if isLoaded {
                                    Text("ĐANG DÙNG")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.18))
                                        .foregroundColor(.green)
                                        .clipShape(Capsule())
                                }
                            }
                            Text("\(file.formattedSize) • \(file.fileName)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if viewModel.isLoadingModel && !isLoaded {
                            ProgressView()
                        } else if isLoaded {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                                .font(.title3)
                        } else {
                            Button("Nạp") {
                                viewModel.loadModel(file)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(.vertical, 2)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            if isLoaded {
                                viewModel.unloadModel()
                            }
                            modelManager.deleteModel(file)
                        } label: {
                            Label("Xóa", systemImage: "trash")
                        }
                    }
                }
            }
        } header: {
            Text("Model đã có trên iPhone (\(modelManager.localModels.count))")
        } footer: {
            Text("Vuốt sang trái để xóa file .gguf và giải phóng dung lượng lưu trữ.")
        }
    }

    private var curatedCatalogSection: some View {
        Section {
            if let err = modelManager.errorMessage ?? importError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.primary)
                }
            }

            ForEach(CatalogModel.curatedCatalog) { item in
                let installed = modelManager.isInstalled(item)
                let downloading = modelManager.activeDownload?.modelID == item.id

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundColor(.secondary)

                            HStack(spacing: 6) {
                                tagPill("\(item.approxSizeMB) MB", color: .blue)
                                tagPill(item.ramBadge, color: .purple)
                                if item.supportsVietnamese {
                                    tagPill("Tiếng Việt", color: .green)
                                }
                            }
                            .padding(.top, 2)
                        }

                        Spacer(minLength: 8)

                        if installed {
                            if let local = modelManager.localFile(for: item) {
                                let isLoaded = viewModel.loadedModel?.url == local.url
                                Button(isLoaded ? "Đang chạy" : "Nạp") {
                                    if !isLoaded {
                                        viewModel.loadModel(local)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .tint(isLoaded ? .green : .accentColor)
                                .controlSize(.small)
                                .disabled(viewModel.isLoadingModel)
                            }
                        } else if downloading {
                            Button("Hủy") {
                                modelManager.cancelDownload()
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                            .controlSize(.small)
                        } else {
                            Button {
                                modelManager.startDownload(catalogModel: item)
                            } label: {
                                Label("Tải", systemImage: "arrow.down.circle.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(modelManager.activeDownload != nil)
                        }
                    }

                    if downloading, let dl = modelManager.activeDownload {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: dl.progress)
                                .tint(.accentColor)
                            HStack {
                                Text(dl.formattedProgress)
                                Spacer()
                                Text("\(Int((dl.progress * 100).rounded()))%")
                                    .monospacedDigit()
                            }
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Kho Model nhẹ đề xuất (Hugging Face)")
        } footer: {
            Text("Chỉ cần mạng Wi-Fi 1 lần để tải file .gguf. Sau đó bạn có thể bật Chế độ máy bay và chat AI 100% offline.")
        }
    }

    private var importSection: some View {
        Section {
            Button {
                showFileImporter = true
            } label: {
                Label("Nhập file .gguf từ ứng dụng Tệp (Files)", systemImage: "folder.badge.plus")
            }

            Button {
                showCustomURLAlert = true
            } label: {
                Label("Tải từ đường dẫn .gguf tùy chỉnh (URL)", systemImage: "link.badge.plus")
            }
            .disabled(modelManager.activeDownload != nil)
        } header: {
            Text("Thêm Model bên ngoài")
        } footer: {
            Text("Bạn cũng có thể chép file .gguf trực tiếp vào thư mục LocalMind AI → Models qua ứng dụng Tệp (Files) hoặc iTunes/Finder.")
        }
    }

    private func tagPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.14))
            .foregroundColor(color)
            .clipShape(Capsule())
    }

    private func memoryColor(_ level: MemoryHealth) -> Color {
        switch level {
        case .comfortable: return .green
        case .caution: return .orange
        case .critical: return .red
        }
    }
}
