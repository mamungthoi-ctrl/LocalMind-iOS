import Foundation

struct CatalogModel: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let fileName: String
    let downloadURL: URL
    let approxSizeMB: Int
    let ramBadge: String
    let recommendedFor4GB: Bool
    let supportsVietnamese: Bool

    /// Curated ultra-lightweight GGUF models verified for 4GB RAM iPhones (iPhone 11 / 12 and older).
    static let curatedCatalog: [CatalogModel] = [
        CatalogModel(
            id: "qwen2.5-0.5b-q4km",
            name: "Qwen2.5 0.5B Instruct",
            subtitle: "Siêu nhẹ • Phản hồi cực nhanh • Tốt nhất để test ngay trên iPhone 4GB RAM",
            fileName: "qwen2.5-0.5b-instruct-q4_k_m.gguf",
            downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf")!,
            approxSizeMB: 398,
            ramBadge: "~650 MB RAM",
            recommendedFor4GB: true,
            supportsVietnamese: true
        ),
        CatalogModel(
            id: "qwen2.5-1.5b-q4km",
            name: "Qwen2.5 1.5B Instruct",
            subtitle: "Tiếng Việt tự nhiên nhất trong tầm 4GB RAM • Cân bằng thông minh & nhẹ",
            fileName: "qwen2.5-1.5b-instruct-q4_k_m.gguf",
            downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
            approxSizeMB: 986,
            ramBadge: "~1.3 GB RAM",
            recommendedFor4GB: true,
            supportsVietnamese: true
        ),
        CatalogModel(
            id: "llama-3.2-1b-q4km",
            name: "Llama 3.2 1B Instruct",
            subtitle: "Chính chủ Meta • Nhẹ, mượt • Mạnh tiếng Anh & tóm tắt",
            fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
            downloadURL: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
            approxSizeMB: 808,
            ramBadge: "~1.1 GB RAM",
            recommendedFor4GB: true,
            supportsVietnamese: false
        ),
        CatalogModel(
            id: "smollm2-360m-q8",
            name: "SmolLM2 360M Instruct",
            subtitle: "Nhẹ nhất • Tốc độ rất cao trên chip A13/A14 • Tiếng Anh",
            fileName: "SmolLM2-360M-Instruct-Q8_0.gguf",
            downloadURL: URL(string: "https://huggingface.co/bartowski/SmolLM2-360M-Instruct-GGUF/resolve/main/SmolLM2-360M-Instruct-Q8_0.gguf")!,
            approxSizeMB: 386,
            ramBadge: "~550 MB RAM",
            recommendedFor4GB: true,
            supportsVietnamese: false
        )
    ]
}

struct LocalModelFile: Identifiable, Hashable {
    var id: String { url.lastPathComponent }
    let name: String
    let fileName: String
    let url: URL
    let sizeBytes: Int64

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

struct ActiveDownloadState: Equatable {
    let modelID: String
    let fileName: String
    var progress: Double // 0.0 ... 1.0
    var bytesWritten: Int64
    var totalBytes: Int64

    var formattedProgress: String {
        let written = ByteCountFormatter.string(fromByteCount: bytesWritten, countStyle: .file)
        if totalBytes > 0 {
            let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
            return "\(written) / \(total)"
        }
        return written
    }
}

/// Manages local `.gguf` files in Documents/Models, Hugging Face downloads, and Files app imports.
@MainActor
final class ModelManager: NSObject, ObservableObject {
    @Published var localModels: [LocalModelFile] = []
    @Published var activeDownload: ActiveDownloadState?
    @Published var errorMessage: String?

    private var downloadTask: URLSessionDownloadTask?
    private var downloadSession: URLSession?
    private var pendingDownloadFileName: String?

    let modelsDirectory: URL

    override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.modelsDirectory = docs.appendingPathComponent("Models", isDirectory: true)
        super.init()

        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForResource = 3600
        self.downloadSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        refreshLocalModels()
    }

    func refreshLocalModels() {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: modelsDirectory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            localModels = []
            return
        }

        localModels = urls
            .filter { $0.pathExtension.lowercased() == "gguf" }
            .compactMap { url in
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                let catalogMatch = CatalogModel.curatedCatalog.first { $0.fileName == url.lastPathComponent }
                let displayName = catalogMatch?.name ?? url.deletingPathExtension().lastPathComponent
                return LocalModelFile(
                    name: displayName,
                    fileName: url.lastPathComponent,
                    url: url,
                    sizeBytes: size
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func isInstalled(_ catalogModel: CatalogModel) -> Bool {
        localModels.contains { $0.fileName == catalogModel.fileName }
    }

    func localFile(for catalogModel: CatalogModel) -> LocalModelFile? {
        localModels.first { $0.fileName == catalogModel.fileName }
    }

    func startDownload(catalogModel: CatalogModel) {
        startCustomDownload(url: catalogModel.downloadURL, fileName: catalogModel.fileName, modelID: catalogModel.id)
    }

    func startCustomDownload(url: URL, fileName: String? = nil, modelID: String? = nil) {
        cancelDownload()
        errorMessage = nil

        let rawName = fileName ?? url.lastPathComponent
        let cleanName = rawName.lowercased().hasSuffix(".gguf") ? rawName : "\(rawName).gguf"
        let id = modelID ?? cleanName

        pendingDownloadFileName = cleanName
        activeDownload = ActiveDownloadState(
            modelID: id,
            fileName: cleanName,
            progress: 0,
            bytesWritten: 0,
            totalBytes: 0
        )

        let task = downloadSession?.downloadTask(with: url)
        downloadTask = task
        task?.resume()
    }

    func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        pendingDownloadFileName = nil
        activeDownload = nil
    }

    func importModel(from sourceURL: URL) throws -> LocalModelFile {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let ext = sourceURL.pathExtension.lowercased()
        guard ext == "gguf" else {
            throw NSError(
                domain: "LocalMind.ModelImport",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Vui lòng chọn tệp có đuôi .gguf"]
            )
        }

        let destinationURL = modelsDirectory.appendingPathComponent(sourceURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)

        refreshLocalModels()
        if let imported = localModels.first(where: { $0.url == destinationURL }) {
            return imported
        }
        let size = (try? destinationURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return LocalModelFile(
            name: destinationURL.deletingPathExtension().lastPathComponent,
            fileName: destinationURL.lastPathComponent,
            url: destinationURL,
            sizeBytes: size
        )
    }

    func deleteModel(_ model: LocalModelFile) {
        try? FileManager.default.removeItem(at: model.url)
        refreshLocalModels()
    }
}

extension ModelManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let fraction: Double = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : 0
        Task { @MainActor in
            guard var state = self.activeDownload else { return }
            state.progress = min(1.0, max(0.0, fraction))
            state.bytesWritten = totalBytesWritten
            state.totalBytes = totalBytesExpectedToWrite
            self.activeDownload = state
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Move synchronously BEFORE returning from delegate callback (iOS deletes temp file right after)
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let modelsDir = docs.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)

        let httpResponse = downloadTask.response as? HTTPURLResponse
        if let status = httpResponse?.statusCode, !(200...299).contains(status) {
            Task { @MainActor in
                self.activeDownload = nil
                self.downloadTask = nil
                self.errorMessage = "Không tải được model (HTTP \(status)). Hãy kiểm tra lại kết nối mạng hoặc đường dẫn."
            }
            return
        }

        let fallbackName = downloadTask.originalRequest?.url?.lastPathComponent ?? "model.gguf"
        let tempCopy = modelsDir.appendingPathComponent(".\(UUID().uuidString).tmp")

        do {
            try FileManager.default.moveItem(at: location, to: tempCopy)
            Task { @MainActor in
                let finalName = self.pendingDownloadFileName ?? fallbackName
                let destination = self.modelsDirectory.appendingPathComponent(finalName)
                do {
                    if FileManager.default.fileExists(atPath: destination.path) {
                        try FileManager.default.removeItem(at: destination)
                    }
                    try FileManager.default.moveItem(at: tempCopy, to: destination)
                    self.activeDownload = nil
                    self.downloadTask = nil
                    self.pendingDownloadFileName = nil
                    self.refreshLocalModels()
                } catch {
                    try? FileManager.default.removeItem(at: tempCopy)
                    self.activeDownload = nil
                    self.downloadTask = nil
                    self.errorMessage = "Lỗi lưu file model: \(error.localizedDescription)"
                }
            }
        } catch {
            Task { @MainActor in
                self.activeDownload = nil
                self.downloadTask = nil
                self.errorMessage = "Lỗi di chuyển file tải xuống: \(error.localizedDescription)"
            }
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error = error else { return }
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        Task { @MainActor in
            self.activeDownload = nil
            self.downloadTask = nil
            self.pendingDownloadFileName = nil
            self.errorMessage = "Tải xuống thất bại: \(error.localizedDescription)"
        }
    }
}
