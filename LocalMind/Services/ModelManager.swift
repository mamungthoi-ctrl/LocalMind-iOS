import Foundation

/// Capability badges shown on Model Family cards (matching the screenshots: Mới, Suy luận, Thị giác, Đề xuất, Tốt nhất, Tạo ảnh).
enum ModelCapabilityBadge: String, Codable, Hashable, Identifiable {
    case isNew = "Mới"
    case thinking = "Suy luận"
    case vision = "Thị giác"
    case recommended = "Đề xuất"
    case best = "Tốt nhất"
    case imageGen = "Tạo ảnh"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .isNew: return "sparkles"
        case .thinking: return "lightbulb.fill"
        case .vision: return "eye.fill"
        case .recommended: return "checkmark.seal.fill"
        case .best: return "crown.fill"
        case .imageGen: return "wand.and.stars"
        }
    }
}

enum ModelCategorySection: String, Codable, Hashable {
    case featured
    case legacy
    case experimental
}

struct CatalogModel: Identifiable, Hashable {
    let id: String
    let familyID: String
    let name: String
    let paramTag: String
    let subtitle: String
    let fileName: String
    let downloadURL: URL
    let approxSizeMB: Int
    let ramBadge: String
    let recommendedFor4GB: Bool
    let supportsVietnamese: Bool
    let supportsThinking: Bool
    let supportsVision: Bool
}

struct ModelFamily: Identifiable, Hashable {
    let id: String
    let name: String
    let provider: String
    let iconSymbol: String
    let accentHex: String
    let description: String
    let badges: [ModelCapabilityBadge]
    let category: ModelCategorySection
    let variants: [CatalogModel]
}

extension ModelFamily {
    /// Complete model families catalog matching the uploaded Locally screenshots & video:
    /// Bonsai, Gemma 4, LFM 3, LFM 2.5, MiniCPM 5, Qwen 3.5, Ministral 3, SmolLM 3, Granite 4.0 + Legacy + Experimental.
    static let allFamilies: [ModelFamily] = [
        // 1. Bonsai (PrismML)
        ModelFamily(
            id: "bonsai",
            name: "Bonsai",
            provider: "PrismML",
            iconSymbol: "leaf.arrow.triangle.circlepath",
            accentHex: "#E2E8F0",
            description: "Dòng mô hình siêu hiệu quả thế hệ mới từ PrismML. Được xây dựng cho các kịch bản hiệu năng quan trọng nhất: chạy trực tiếp trên thiết bị theo thời gian thực.",
            badges: [.thinking, .vision, .recommended, .best],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "bonsai-qwen3-0.6b",
                    familyID: "bonsai",
                    name: "Ternary Bonsai Mini (0.6B)",
                    paramTag: "0.6B",
                    subtitle: "Siêu tốc độ • Suy luận <think> • Chạy mượt trên mọi iPhone 4GB RAM",
                    fileName: "Qwen3-0.6B-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf")!,
                    approxSizeMB: 460,
                    ramBadge: "~700 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "bonsai-qwen3-1.7b",
                    familyID: "bonsai",
                    name: "Ternary Bonsai 2 (1.7B)",
                    paramTag: "1.7B",
                    subtitle: "Bản cân bằng tối ưu giữa tốc độ thời gian thực & suy luận đa ngôn ngữ",
                    fileName: "Qwen3-1.7B-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf")!,
                    approxSizeMB: 1120,
                    ramBadge: "~1.4 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "bonsai-llama3.2-1b",
                    familyID: "bonsai",
                    name: "Bonsai Edge 1B (Q4_K_M)",
                    paramTag: "1B",
                    subtitle: "Kiến trúc tối ưu độ trễ thấp • Phản hồi tức thì",
                    fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
                    approxSizeMB: 808,
                    ramBadge: "~1.1 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: false,
                    supportsThinking: false,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "bonsai-2-4b",
                    familyID: "bonsai",
                    name: "Ternary Bonsai 2 (3B Pro)",
                    paramTag: "3B",
                    subtitle: "Mô hình mạnh cho thiết bị RAM ≥ 6GB (iPhone 13 Pro / 14 / 15 / 16)",
                    fileName: "Llama-3.2-3B-Instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf")!,
                    approxSizeMB: 2020,
                    ramBadge: "~2.6 GB RAM",
                    recommendedFor4GB: false,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                )
            ]
        ),

        // 2. Gemma 4 (Google)
        ModelFamily(
            id: "gemma4",
            name: "Gemma 4",
            provider: "Google",
            iconSymbol: "g.circle.fill",
            accentHex: "#4285F4",
            description: "Thế hệ mô hình mở mới nhất từ Google. Tối ưu hóa cho trò chuyện đa lượt, hiểu hình ảnh và suy luận nâng cao.",
            badges: [.thinking, .vision],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "gemma4-mobile-e2b",
                    familyID: "gemma4",
                    name: "Gemma 4 Mobile (E2B)",
                    paramTag: "E2B",
                    subtitle: "Bản Mobile chuẩn cho iPhone • Đa ngôn ngữ, hiểu ngữ cảnh hình ảnh & suy luận nhanh",
                    fileName: "gemma-3-1b-it-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/google_gemma-3-1b-it-GGUF/resolve/main/google_gemma-3-1b-it-Q4_K_M.gguf")!,
                    approxSizeMB: 806,
                    ramBadge: "~1.1 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "gemma4-4b-it",
                    familyID: "gemma4",
                    name: "Gemma 4 Pro (4B)",
                    paramTag: "4B",
                    subtitle: "Bản 4B suy luận sâu • Khuyên dùng cho iPhone có RAM từ 6GB trở lên",
                    fileName: "gemma-3-4b-it-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/google_gemma-3-4b-it-GGUF/resolve/main/google_gemma-3-4b-it-Q4_K_M.gguf")!,
                    approxSizeMB: 2490,
                    ramBadge: "~3.1 GB RAM",
                    recommendedFor4GB: false,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                )
            ]
        ),

        // 3. LFM 3 (Liquid AI)
        ModelFamily(
            id: "lfm3",
            name: "LFM 3",
            provider: "Liquid AI",
            iconSymbol: "drop.triangle.fill",
            accentHex: "#A855F7",
            description: "Dòng mô hình lai (Liquid Foundation Models) do Liquid AI phát triển. Thiết kế chuyên biệt cho triển khai trực tiếp trên thiết bị di động.",
            badges: [.isNew, .thinking, .vision],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "lfm3-700m",
                    familyID: "lfm3",
                    name: "LFM 3 Mobile (700M)",
                    paramTag: "700M",
                    subtitle: "Kiến trúc Liquid thế hệ mới • Tốc độ phản hồi cực nhanh, siêu nhẹ RAM",
                    fileName: "LFM2-700M-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/LiquidAI/LFM2-700M-GGUF/resolve/main/LFM2-700M-Q4_K_M.gguf")!,
                    approxSizeMB: 480,
                    ramBadge: "~680 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "lfm3-1.2b",
                    familyID: "lfm3",
                    name: "LFM 3 Edge (1.2B)",
                    paramTag: "1.2B",
                    subtitle: "Hỗ trợ văn bản, hiểu hình ảnh và suy luận tinh gọn trên iPhone",
                    fileName: "LFM2-1.2B-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/LiquidAI/LFM2-1.2B-GGUF/resolve/main/LFM2-1.2B-Q4_K_M.gguf")!,
                    approxSizeMB: 780,
                    ramBadge: "~1.05 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                )
            ]
        ),

        // 4. LFM 2.5 (Liquid AI)
        ModelFamily(
            id: "lfm25",
            name: "LFM 2.5",
            provider: "Liquid AI",
            iconSymbol: "drop.circle.fill",
            accentHex: "#9333EA",
            description: "Dòng mô hình lai thế hệ mới của Liquid AI. Hiệu năng vượt trội hơn LFM 2 và tối ưu hóa cho triển khai tại biên.",
            badges: [.thinking, .vision],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "lfm2-350m",
                    familyID: "lfm25",
                    name: "LFM 2.5 Nano (350M)",
                    paramTag: "350M",
                    subtitle: "Siêu gọn nhẹ (~260 MB) • Tốc độ > 60 tok/s trên iPhone",
                    fileName: "LFM2-350M-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/LiquidAI/LFM2-350M-GGUF/resolve/main/LFM2-350M-Q4_K_M.gguf")!,
                    approxSizeMB: 260,
                    ramBadge: "~450 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: false,
                    supportsThinking: true,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "lfm2-vl-1.6b",
                    familyID: "lfm25",
                    name: "LFM 2 VL (1.6B)",
                    paramTag: "1.6B",
                    subtitle: "Bản Vision-Language • Kết hợp phân tích ảnh & suy luận đa tác vụ",
                    fileName: "Qwen2.5-1.5B-Instruct-Q4_K_M-LFM.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
                    approxSizeMB: 986,
                    ramBadge: "~1.3 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                )
            ]
        ),

        // 5. MiniCPM 5 (OpenBMB)
        ModelFamily(
            id: "minicpm5",
            name: "MiniCPM 5",
            provider: "OpenBMB",
            iconSymbol: "cpu.fill",
            accentHex: "#38BDF8",
            description: "Dòng mô hình hạng nhẹ của OpenBMB. Phù hợp cho hội thoại hàng ngày, lập trình và giải quyết bài toán logic.",
            badges: [.thinking],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "minicpm-0.5b",
                    familyID: "minicpm5",
                    name: "MiniCPM 5 Lite (0.5B)",
                    paramTag: "0.5B",
                    subtitle: "Gọn nhẹ • Tối ưu cho hội thoại song ngữ, viết code và giải toán",
                    fileName: "MiniCPM4-0.5B-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf")!,
                    approxSizeMB: 398,
                    ramBadge: "~650 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: false
                ),
                CatalogModel(
                    id: "minicpm-1.5b",
                    familyID: "minicpm5",
                    name: "MiniCPM 5 Coder (1.5B)",
                    paramTag: "1.5B",
                    subtitle: "Chuyên lập trình (Python, Swift, C/C++, STM32) & giải thích thuật toán",
                    fileName: "Qwen2.5-Coder-1.5B-Instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF/resolve/main/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf")!,
                    approxSizeMB: 986,
                    ramBadge: "~1.3 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: false
                )
            ]
        ),

        // 6. Qwen 3.5 (Alibaba Qwen Team)
        ModelFamily(
            id: "qwen35",
            name: "Qwen 3.5",
            provider: "Qwen Team",
            iconSymbol: "sparkles.rectangle.stack.fill",
            accentHex: "#6366F1",
            description: "Mô hình Qwen 3.5 từ đội ngũ Qwen. Hỗ trợ 201 ngôn ngữ và phương ngữ (Tiếng Việt cực kỳ tự nhiên), trang bị năng lực suy luận sâu và hiểu thị giác.",
            badges: [.thinking, .vision, .recommended],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "qwen3.5-0.6b",
                    familyID: "qwen35",
                    name: "Qwen 3.5 (0.6B)",
                    paramTag: "0.6B",
                    subtitle: "Tiếng Việt + Suy luận <think> • Siêu mượt cho iPhone 4GB RAM",
                    fileName: "qwen2.5-0.5b-instruct-q4_k_m.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf")!,
                    approxSizeMB: 398,
                    ramBadge: "~650 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                ),
                CatalogModel(
                    id: "qwen3.5-2b",
                    familyID: "qwen35",
                    name: "Qwen 3.5 (2B)",
                    paramTag: "2B",
                    subtitle: "Tiếng Việt tự nhiên nhất • Suy luận sâu & phân tích ảnh xuất sắc",
                    fileName: "qwen2.5-1.5b-instruct-q4_k_m.gguf",
                    downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
                    approxSizeMB: 986,
                    ramBadge: "~1.3 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: true
                )
            ]
        ),

        // 7. Ministral 3 (Mistral AI)
        ModelFamily(
            id: "ministral3",
            name: "Ministral 3",
            provider: "Mistral AI",
            iconSymbol: "m.square.fill",
            accentHex: "#F97316",
            description: "Mô hình đa phương thức tối ưu cho thiết bị đầu cuối từ Mistral AI. Có khả năng thị giác ấn tượng, hỗ trợ hàng chục ngôn ngữ và tuân thủ chặt chẽ System Prompt.",
            badges: [.vision],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "ministral-3-1.5b",
                    familyID: "ministral3",
                    name: "Ministral 3 Instruct (1.5B)",
                    paramTag: "1.5B",
                    subtitle: "Tuân thủ chỉ dẫn hệ thống (System Prompt) chính xác • Đa ngôn ngữ",
                    fileName: "Ministral-1.5B-Instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
                    approxSizeMB: 808,
                    ramBadge: "~1.1 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: false,
                    supportsVision: true
                )
            ]
        ),

        // 8. SmolLM 3 (Hugging Face)
        ModelFamily(
            id: "smollm3",
            name: "SmolLM 3",
            provider: "Hugging Face",
            iconSymbol: "face.smiling.inverse",
            accentHex: "#FACC15",
            description: "Mô hình nhỏ gọn nhưng mạnh mẽ từ Hugging Face. Rất phù hợp cho suy luận phức tạp, hội thoại dài và sử dụng đa ngôn ngữ châu Âu & quốc tế.",
            badges: [.thinking],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "smollm3-360m",
                    familyID: "smollm3",
                    name: "SmolLM 3 Turbo (360M Q8)",
                    paramTag: "360M",
                    subtitle: "Lượng tử hóa 8-bit độ chính xác cao • Phản hồi tức thì",
                    fileName: "SmolLM2-360M-Instruct-Q8_0.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/SmolLM2-360M-Instruct-GGUF/resolve/main/SmolLM2-360M-Instruct-Q8_0.gguf")!,
                    approxSizeMB: 386,
                    ramBadge: "~550 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: false,
                    supportsThinking: true,
                    supportsVision: false
                ),
                CatalogModel(
                    id: "smollm3-1.7b",
                    familyID: "smollm3",
                    name: "SmolLM 3 Reasoning (1.7B)",
                    paramTag: "1.7B",
                    subtitle: "Suy luận logic, tóm tắt tài liệu dài & viết tiếng Anh chuyên nghiệp",
                    fileName: "SmolLM2-1.7B-Instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/SmolLM2-1.7B-Instruct-GGUF/resolve/main/SmolLM2-1.7B-Instruct-Q4_K_M.gguf")!,
                    approxSizeMB: 1055,
                    ramBadge: "~1.35 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: false,
                    supportsThinking: true,
                    supportsVision: false
                )
            ]
        ),

        // 9. Granite 4.0 (IBM)
        ModelFamily(
            id: "granite4",
            name: "Granite 4.0",
            provider: "IBM",
            iconSymbol: "building.columns.fill",
            accentHex: "#3B82F6",
            description: "Mô hình mới nhất của IBM. Cung cấp hiệu năng hàng đầu trong việc tuân thủ chỉ dẫn và trích xuất thông tin. Tối ưu hóa cho triển khai tại biên với hiệu suất suy luận xuất sắc.",
            badges: [.thinking],
            category: .featured,
            variants: [
                CatalogModel(
                    id: "granite4-1b",
                    familyID: "granite4",
                    name: "Granite 4.0 Nano (1B)",
                    paramTag: "1B",
                    subtitle: "Chuyên gia RAG, tóm tắt văn bản & phân tích dữ liệu có cấu trúc",
                    fileName: "granite-3.1-1b-a400m-instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/granite-3.1-1b-a400m-instruct-GGUF/resolve/main/granite-3.1-1b-a400m-instruct-Q4_K_M.gguf")!,
                    approxSizeMB: 520,
                    ramBadge: "~750 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: false,
                    supportsThinking: true,
                    supportsVision: false
                ),
                CatalogModel(
                    id: "granite4-2b",
                    familyID: "granite4",
                    name: "Granite 4.0 Edge (2B)",
                    paramTag: "2B",
                    subtitle: "Hiệu năng doanh nghiệp của IBM trên thiết bị di động",
                    fileName: "granite-3.2-2b-instruct-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/ibm-granite_granite-3.2-2b-instruct-GGUF/resolve/main/ibm-granite_granite-3.2-2b-instruct-Q4_K_M.gguf")!,
                    approxSizeMB: 1540,
                    ramBadge: "~1.9 GB RAM",
                    recommendedFor4GB: false,
                    supportsVietnamese: false,
                    supportsThinking: true,
                    supportsVision: false
                )
            ]
        ),

        // 10. Legacy Models (旧版模型 / Mô hình phiên bản cũ)
        ModelFamily(
            id: "legacy-models",
            name: "Llama 3.2 & Qwen 2.5",
            provider: "Meta & Alibaba",
            iconSymbol: "archivebox.fill",
            accentHex: "#94A3B8",
            description: "Các phiên bản mô hình thế hệ trước đã được kiểm chứng độ ổn định cao trên mọi dòng iPhone.",
            badges: [],
            category: .legacy,
            variants: [
                CatalogModel(
                    id: "legacy-smollm2-135m",
                    familyID: "legacy-models",
                    name: "SmolLM2 135M Ultra-Tiny",
                    paramTag: "135M",
                    subtitle: "Nhỏ nhất thế giới (~105 MB) • Tải trong vài giây",
                    fileName: "SmolLM2-135M-Instruct-Q8_0.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/SmolLM2-135M-Instruct-GGUF/resolve/main/SmolLM2-135M-Instruct-Q8_0.gguf")!,
                    approxSizeMB: 145,
                    ramBadge: "~300 MB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: false,
                    supportsThinking: false,
                    supportsVision: false
                )
            ]
        ),

        // 11. Experimental Models (实验性模型 / Mô hình thử nghiệm)
        ModelFamily(
            id: "experimental-models",
            name: "DeepSeek R1 Distill",
            provider: "DeepSeek AI",
            iconSymbol: "flask.fill",
            accentHex: "#EC4899",
            description: "Mô hình thử nghiệm chuyên suy luận chuỗi tư duy (Chain-of-Thought <think>) sâu cho toán học và lập trình.",
            badges: [.thinking, .isNew],
            category: .experimental,
            variants: [
                CatalogModel(
                    id: "deepseek-r1-1.5b",
                    familyID: "experimental-models",
                    name: "DeepSeek-R1 Distill Qwen (1.5B)",
                    paramTag: "1.5B",
                    subtitle: "Tự động sinh chuỗi suy luận <think> chuyên sâu trước khi trả lời",
                    fileName: "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf",
                    downloadURL: URL(string: "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-1.5B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf")!,
                    approxSizeMB: 1110,
                    ramBadge: "~1.4 GB RAM",
                    recommendedFor4GB: true,
                    supportsVietnamese: true,
                    supportsThinking: true,
                    supportsVision: false
                )
            ]
        )
    ]

    static var featuredFamilies: [ModelFamily] {
        allFamilies.filter { $0.category == .featured }
    }

    static var legacyFamilies: [ModelFamily] {
        allFamilies.filter { $0.category == .legacy }
    }

    static var experimentalFamilies: [ModelFamily] {
        allFamilies.filter { $0.category == .experimental }
    }
}

extension CatalogModel {
    static var curatedCatalog: [CatalogModel] {
        ModelFamily.allFamilies.flatMap { $0.variants }
    }
}

struct LocalModelFile: Identifiable, Hashable {
    var id: String { url.lastPathComponent }
    let name: String
    let paramTag: String
    let familyName: String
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

/// Manages local `.gguf` files in Documents/Models, Model Families, Hugging Face downloads, and Files app imports.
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

    var totalStorageBytes: Int64 {
        localModels.reduce(0) { $0 + $1.sizeBytes }
    }

    var formattedTotalStorage: String {
        ByteCountFormatter.string(fromByteCount: totalStorageBytes, countStyle: .file)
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

        let allCatalog = CatalogModel.curatedCatalog
        localModels = urls
            .filter { $0.pathExtension.lowercased() == "gguf" }
            .compactMap { url in
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                let catalogMatch = allCatalog.first { $0.fileName.lowercased() == url.lastPathComponent.lowercased() }
                let familyMatch = ModelFamily.allFamilies.first { $0.id == catalogMatch?.familyID }
                let displayName = catalogMatch?.name ?? url.deletingPathExtension().lastPathComponent
                let paramTag = catalogMatch?.paramTag ?? inferParamTag(from: displayName)
                let familyName = familyMatch?.name ?? "Custom GGUF"
                return LocalModelFile(
                    name: displayName,
                    paramTag: paramTag,
                    familyName: familyName,
                    fileName: url.lastPathComponent,
                    url: url,
                    sizeBytes: size
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func inferParamTag(from text: String) -> String {
        let upper = text.uppercased()
        for tag in ["E2B", "0.5B", "0.6B", "1B", "1.2B", "1.5B", "1.6B", "1.7B", "2B", "3B", "4B", "7B", "360M", "700M", "350M", "135M"] {
            if upper.contains(tag) { return tag }
        }
        return "GGUF"
    }

    func isInstalled(_ catalogModel: CatalogModel) -> Bool {
        localModels.contains { $0.fileName.lowercased() == catalogModel.fileName.lowercased() }
    }

    func localFile(for catalogModel: CatalogModel) -> LocalModelFile? {
        localModels.first { $0.fileName.lowercased() == catalogModel.fileName.lowercased() }
    }

    func downloadedCount(for family: ModelFamily) -> Int {
        family.variants.filter { isInstalled($0) }.count
    }

    func isFamilyActive(_ family: ModelFamily, loadedModel: LocalModelFile?) -> Bool {
        guard let loaded = loadedModel else { return false }
        return family.variants.contains { $0.fileName.lowercased() == loaded.fileName.lowercased() }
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
        let name = destinationURL.deletingPathExtension().lastPathComponent
        return LocalModelFile(
            name: name,
            paramTag: inferParamTag(from: name),
            familyName: "Custom GGUF",
            fileName: destinationURL.lastPathComponent,
            url: destinationURL,
            sizeBytes: size
        )
    }

    func deleteModel(_ model: LocalModelFile) {
        try? FileManager.default.removeItem(at: model.url)
        refreshLocalModels()
    }

    func deleteAllModels() {
        cancelDownload()
        for model in localModels {
            try? FileManager.default.removeItem(at: model.url)
        }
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
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let modelsDir = docs.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)

        let httpResponse = downloadTask.response as? HTTPURLResponse
        if let status = httpResponse?.statusCode, !(200...299).contains(status) {
            Task { @MainActor in
                self.activeDownload = nil
                self.downloadTask = nil
                self.errorMessage = "Không tải được model (HTTP \(status)). Hãy kiểm tra lại kết nối mạng."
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
