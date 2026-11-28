import Foundation
import UIKit
import Vision
import PDFKit

/// Extracts rich visual & textual information from attached images and documents 100% offline on-device
/// using Apple's Neural Engine (`Vision` framework) and `PDFKit`, enabling even text-only GGUF models
/// to analyze photos, read screenshots/receipts/books, and inspect documents offline.
enum VisionAnalyzerService {

    struct ImageAnalysisResult {
        let ocrText: String
        let classifications: [String]
        let faceCount: Int
        let dominantColors: [String]
        let resolution: String
        let summaryContext: String
    }

    /// Analyzes a UIImage using Apple Vision (OCR text recognition + scene classification + face detection + color palette).
    static func analyzeImage(_ image: UIImage) async -> ImageAnalysisResult {
        guard let cgImage = image.cgImage else {
            return ImageAnalysisResult(
                ocrText: "",
                classifications: [],
                faceCount: 0,
                dominantColors: [],
                resolution: "\(Int(image.size.width))x\(Int(image.size.height))",
                summaryContext: "[Hình ảnh đính kèm]"
            )
        }

        let width = cgImage.width
        let height = cgImage.height
        let resolution = "\(width)×\(height)"
        let colors = extractDominantColorDescriptions(from: cgImage)

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var recognizedLines: [String] = []
                var sceneLabels: [String] = []
                var facesDetected = 0

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

                // 1. Fast & accurate multilingual OCR (supports Vietnamese, English, Chinese, etc. on iOS 16+)
                let textRequest = VNRecognizeTextRequest { request, _ in
                    guard let observations = request.results as? [VNRecognizedTextObservation] else { return }
                    for obs in observations {
                        if let top = obs.topCandidates(1).first, top.confidence > 0.35 {
                            recognizedLines.append(top.string)
                        }
                    }
                }
                textRequest.recognitionLevel = .accurate
                textRequest.usesLanguageCorrection = true
                if #available(iOS 16.0, *) {
                    textRequest.automaticallyDetectsLanguage = true
                }

                // 2. Scene & Object Classification
                let classifyRequest = VNClassifyImageRequest { request, _ in
                    guard let observations = request.results as? [VNClassificationObservation] else { return }
                    sceneLabels = observations
                        .filter { $0.confidence >= 0.25 }
                        .prefix(6)
                        .map { "\($0.identifier.replacingOccurrences(of: "_", with: " ")) (\(Int($0.confidence * 100))%)" }
                }

                // 3. Face detection count
                let faceRequest = VNDetectFaceRectanglesRequest { request, _ in
                    if let results = request.results as? [VNFaceObservation] {
                        facesDetected = results.count
                    }
                }

                try? handler.perform([textRequest, classifyRequest, faceRequest])

                let fullOCR = recognizedLines.joined(separator: "\n")
                let truncatedOCR = fullOCR.count > 1400 ? String(fullOCR.prefix(1400)) + "…" : fullOCR

                var contextParts: [String] = []
                contextParts.append("Độ phân giải ảnh: \(resolution)")
                if !colors.isEmpty {
                    contextParts.append("Tông màu chủ đạo: \(colors.joined(separator: ", "))")
                }
                if !sceneLabels.isEmpty {
                    contextParts.append("Nhận diện bối cảnh/vật thể (Apple Vision): \(sceneLabels.joined(separator: ", "))")
                }
                if facesDetected > 0 {
                    contextParts.append("Phát hiện khuôn mặt: \(facesDetected) người")
                }
                if !truncatedOCR.isEmpty {
                    contextParts.append("Văn bản đọc được trong ảnh (OCR):\n\"\"\"\n\(truncatedOCR)\n\"\"\"")
                }

                let summary = """
                [THÔNG TIN THỊ GIÁC TỪ ẢNH ĐÍNH KÈM]
                \(contextParts.joined(separator: "\n"))
                [/THÔNG TIN THỊ GIÁC]
                """

                continuation.resume(
                    returning: ImageAnalysisResult(
                        ocrText: truncatedOCR,
                        classifications: sceneLabels,
                        faceCount: facesDetected,
                        dominantColors: colors,
                        resolution: resolution,
                        summaryContext: summary
                    )
                )
            }
        }
    }

    /// Saves a UIImage into `Documents/Attachments` and returns a `MessageAttachment` with offline Vision analysis.
    static func saveAndAnalyzeImage(_ image: UIImage) async throws -> MessageAttachment {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let folder = docs.appendingPathComponent("Attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let id = UUID()
        let fileName = "photo_\(Int(Date().timeIntervalSince1970))_\(id.uuidString.prefix(6)).jpg"
        let relativePath = "Attachments/\(fileName)"
        let fileURL = docs.appendingPathComponent(relativePath)

        // Downscale oversized camera photos slightly to save storage & RAM on 4GB devices
        let resized = downscaleIfNeeded(image, maxDimension: 1280)
        guard let data = resized.jpegData(compressionQuality: 0.84) else {
            throw NSError(domain: "LocalMind.Vision", code: 1, userInfo: [NSLocalizedDescriptionKey: "Không thể nén dữ liệu hình ảnh."])
        }
        try data.write(to: fileURL, options: .atomic)

        let analysis = await analyzeImage(resized)
        return MessageAttachment(
            id: id,
            kind: .image,
            fileName: fileName,
            relativePath: relativePath,
            extractedContext: analysis.summaryContext,
            width: Int(resized.size.width),
            height: Int(resized.size.height)
        )
    }

    /// Saves and extracts text from a user-selected document (`.txt`, `.md`, `.json`, `.py`, `.swift`, `.csv`, `.pdf`, etc.).
    static func importDocument(from sourceURL: URL) throws -> MessageAttachment {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let folder = docs.appendingPathComponent("Attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let id = UUID()
        let originalName = sourceURL.lastPathComponent
        let safeName = "\(Int(Date().timeIntervalSince1970))_\(originalName)"
        let relativePath = "Attachments/\(safeName)"
        let destURL = docs.appendingPathComponent(relativePath)

        if FileManager.default.fileExists(atPath: destURL.path) {
            try FileManager.default.removeItem(at: destURL)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destURL)

        let ext = sourceURL.pathExtension.lowercased()
        var extracted = ""

        if ext == "pdf", let pdf = PDFDocument(url: destURL) {
            var pagesText: [String] = []
            let maxPages = min(pdf.pageCount, 12)
            for i in 0..<maxPages {
                if let pageStr = pdf.page(at: i)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !pageStr.isEmpty {
                    pagesText.append("--- Trang \(i + 1) ---\n\(pageStr)")
                }
            }
            extracted = pagesText.joined(separator: "\n")
        } else if let text = try? String(contentsOf: destURL, encoding: .utf8) {
            extracted = text
        } else if let data = try? Data(contentsOf: destURL),
                  let ascii = String(data: data.prefix(4096), encoding: .ascii) {
            extracted = ascii
        }

        let cleanText = extracted.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = cleanText.count > 2200 ? String(cleanText.prefix(2200)) + "\n…[Đã cắt bớt để tối ưu bộ nhớ]" : cleanText
        let contextBlock = clipped.isEmpty
            ? "[Tệp đính kèm: \(originalName)]"
            : "[NỘI DUNG TỆP ĐÍNH KÈM: \(originalName)]\n\"\"\"\n\(clipped)\n\"\"\"\n[/NỘI DUNG TỆP]"

        return MessageAttachment(
            id: id,
            kind: .document,
            fileName: originalName,
            relativePath: relativePath,
            extractedContext: contextBlock
        )
    }

    // MARK: - Helpers

    private static func downscaleIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: round(size.width * scale), height: round(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    private static func extractDominantColorDescriptions(from cgImage: CGImage) -> [String] {
        let thumbW = 16
        let thumbH = 16
        var raw = [UInt8](repeating: 0, count: thumbW * thumbH * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &raw,
            width: thumbW,
            height: thumbH,
            bitsPerComponent: 8,
            bytesPerRow: thumbW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return []
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: thumbW, height: thumbH))

        var counts: [String: Int] = [:]
        for i in stride(from: 0, to: raw.count, by: 4) {
            let r = Double(raw[i]) / 255.0
            let g = Double(raw[i + 1]) / 255.0
            let b = Double(raw[i + 2]) / 255.0
            let name = classifyColorName(r: r, g: g, b: b)
            counts[name, default: 0] += 1
        }
        return counts.sorted { $0.value > $1.value }.prefix(3).map { $0.key }
    }

    private static func classifyColorName(r: Double, g: Double, b: Double) -> String {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let lum = (r + g + b) / 3.0
        if lum < 0.16 { return "Đen / Tối" }
        if lum > 0.85 && (maxC - minC) < 0.12 { return "Trắng / Sáng" }
        if (maxC - minC) < 0.12 { return "Xám bạc" }
        if r >= g && r >= b {
            if g > 0.55 && b < 0.35 { return "Vàng / Cam" }
            if b > 0.55 { return "Hồng / Tím" }
            return "Đỏ / Cam ấm"
        } else if g >= r && g >= b {
            if b > 0.5 { return "Xanh ngọc (Cyan)" }
            return "Xanh lá"
        } else {
            if r > 0.45 { return "Tím (Violet)" }
            return "Xanh dương"
        }
    }
}
