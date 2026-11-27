import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: ChatViewModel
    @ObservedObject var store: ConversationStore
    @Environment(\.dismiss) private var dismiss

    private let contextChoices = [512, 1024, 2048, 4096]
    private let maxTokenChoices = [128, 256, 512, 1024, 2048]

    var body: some View {
        NavigationStack {
            Form {
                systemPromptSection
                samplingSection
                contextAndPerformanceSection
                resetSection
            }
            .navigationTitle("Cấu hình AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Lưu") {
                        viewModel.applyUpdatedSettings()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Sections

    private var systemPromptSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SystemPromptPreset.presets) { preset in
                        Button {
                            store.settings.systemPrompt = preset.prompt
                        } label: {
                            Label(preset.name, systemImage: preset.icon)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.accentColor.opacity(0.12))
                                .foregroundColor(.accentColor)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            TextEditor(text: $store.settings.systemPrompt)
                .font(.subheadline)
                .frame(minHeight: 105)
        } header: {
            Text("System Prompt (Vai trò của AI)")
        } footer: {
            Text("Định hướng phong cách và ngôn ngữ trả lời của AI trong mọi cuộc trò chuyện.")
        }
    }

    private var samplingSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Temperature (Độ sáng tạo)")
                    Spacer()
                    Text(String(format: "%.2f", store.settings.temperature))
                        .monospacedDigit()
                        .foregroundColor(.accentColor)
                        .fontWeight(.semibold)
                }
                Slider(value: $store.settings.temperature, in: 0.0...1.5, step: 0.05)
                Text(temperatureHint)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Top-P (Nucleus Sampling)")
                    Spacer()
                    Text(String(format: "%.2f", store.settings.topP))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }
                Slider(value: $store.settings.topP, in: 0.1...1.0, step: 0.05)
            }
            .padding(.vertical, 2)

            Stepper(value: $store.settings.topK, in: 1...100, step: 5) {
                HStack {
                    Text("Top-K")
                    Spacer()
                    Text("\(store.settings.topK)")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("Tham số sinh văn bản (Sampling)")
        }
    }

    private var contextAndPerformanceSection: some View {
        Section {
            Picker("Context Length (Ngữ cảnh)", selection: $store.settings.contextLength) {
                ForEach(contextChoices, id: \.self) { ctx in
                    Text("\(ctx) tokens").tag(ctx)
                }
            }

            if store.settings.contextLength >= 2048 && viewModel.memorySnapshot.isLowMemoryDevice {
                Label(
                    "Context ≥ 2048 tiêu tốn nhiều KV-Cache RAM trên iPhone 4GB. Nếu bị văng app hãy hạ về 1024 hoặc 512.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundColor(.orange)
            }

            Picker("Độ dài trả lời tối đa", selection: $store.settings.maxOutputTokens) {
                ForEach(maxTokenChoices, id: \.self) { count in
                    Text("\(count) tokens").tag(count)
                }
            }

            Toggle("Tăng tốc GPU bằng Apple Metal", isOn: $store.settings.useMetalGPU)

            if store.settings.useMetalGPU {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Số lớp chạy trên GPU (n_gpu_layers)")
                        Spacer()
                        Text(store.settings.gpuLayers >= 99 ? "Tất cả (99)" : "\(store.settings.gpuLayers)")
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(store.settings.gpuLayers) },
                            set: { store.settings.gpuLayers = Int($0.rounded()) }
                        ),
                        in: 0...99,
                        step: 1
                    )
                }
            }

            Stepper(
                value: $store.settings.cpuThreads,
                in: 1...max(2, ProcessInfo.processInfo.processorCount)
            ) {
                HStack {
                    Text("Luồng CPU (Threads)")
                    Spacer()
                    Text("\(store.settings.cpuThreads)")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("Bộ nhớ & Phần cứng (Tối ưu iPhone 4GB)")
        } footer: {
            Text("Thay đổi Context Length hoặc Metal GPU sẽ tự động áp dụng lại khi bạn bấm Lưu.")
        }
    }

    private var resetSection: some View {
        Section {
            Button(role: .destructive) {
                store.resetSettingsTo4GBDefaults()
            } label: {
                Label("Khôi phục mặc định an toàn cho iPhone 4GB", systemImage: "arrow.counterclockwise")
            }
        }
    }

    private var temperatureHint: String {
        switch store.settings.temperature {
        case ..<0.2: return "0.0–0.2: Chính xác, ít biến thiên (phù hợp code, dịch thuật)"
        case ..<0.85: return "0.5–0.8: Cân bằng tự nhiên (khuyên dùng cho chat hằng ngày)"
        default: return "0.9+: Rất sáng tạo, linh hoạt hơn nhưng dễ lan man"
        }
    }
}
