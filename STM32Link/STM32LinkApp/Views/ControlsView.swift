import SwiftUI

struct ControlsView: View {
    @ObservedObject var client: STM32Client

    @State private var editingSwitch: SwitchControlItem?
    @State private var showAddMacroSheet = false
    @State private var newMacroLabel = ""
    @State private var newMacroCommand = ""
    @State private var newMacroDanger = false

    private let switchColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    emergencyStopButton
                    switchesSection
                    slidersSection
                    macrosSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Điều khiển STM32")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            showAddMacroSheet = true
                        } label: {
                            Label("Thêm nút lệnh nhanh", systemImage: "plus.circle")
                        }
                        Button(role: .destructive) {
                            client.resetControlsToDefaults()
                        } label: {
                            Label("Khôi phục nút mặc định", systemImage: "arrow.counterclockwise")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(item: $editingSwitch) { item in
                SwitchEditorSheet(item: item) { updated in
                    if let idx = client.switches.firstIndex(where: { $0.id == updated.id }) {
                        client.switches[idx] = updated
                    }
                }
            }
            .alert("Thêm nút lệnh nhanh (Macro)", isPresented: $showAddMacroSheet) {
                TextField("Tên nút (vd: Bật bơm)", text: $newMacroLabel)
                TextField("Lệnh UART (vd: PUMP=1)", text: $newMacroCommand)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Hủy", role: .cancel) {
                    newMacroLabel = ""
                    newMacroCommand = ""
                }
                Button("Thêm") {
                    let lbl = newMacroLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cmd = newMacroCommand.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !lbl.isEmpty && !cmd.isEmpty {
                        client.macros.append(MacroButtonItem(label: lbl, command: cmd, isDanger: newMacroDanger))
                    }
                    newMacroLabel = ""
                    newMacroCommand = ""
                }
            } message: {
                Text("Nút này sẽ gửi trực tiếp chuỗi lệnh UART qua Python Server tới STM32.")
            }
        }
    }

    // MARK: - Sections

    private var emergencyStopButton: some View {
        Button {
            client.sendEmergencyStop()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "octagon.fill")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("DỪNG KHẨN CẤP (STOP)")
                        .font(.subheadline.weight(.heavy))
                    Text("Gửi lệnh STOP và đưa tất cả công tắc / PWM về 0")
                        .font(.caption2)
                        .opacity(0.9)
                }
                Spacer()
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color.red, Color.red.opacity(0.8)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!client.connectionState.isConnected)
        .opacity(client.connectionState.isConnected ? 1.0 : 0.55)
    }

    private var switchesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Công tắc LED / Relay")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Text("Nhấn giữ để sửa lệnh")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            LazyVGrid(columns: switchColumns, spacing: 12) {
                ForEach(client.switches) { item in
                    Button {
                        client.toggleSwitch(id: item.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: item.icon)
                                    .font(.title2)
                                    .foregroundColor(item.isOn ? .white : .accentColor)
                                Spacer()
                                Text(item.isOn ? "ON" : "OFF")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(item.isOn ? Color.white.opacity(0.24) : Color(.tertiarySystemFill))
                                    .foregroundColor(item.isOn ? .white : .secondary)
                                    .clipShape(Capsule())
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(item.isOn ? .white : .primary)
                                Text(item.isOn ? item.onCommand : item.offCommand)
                                    .font(.caption2.monospaced())
                                    .foregroundColor(item.isOn ? .white.opacity(0.85) : .secondary)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(item.isOn ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            editingSwitch = item
                        } label: {
                            Label("Sửa tên & lệnh UART", systemImage: "pencil")
                        }
                    }
                }
            }
        }
    }

    private var slidersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Điều chỉnh PWM / Servo / Tốc độ")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)

            ForEach(client.sliders) { slider in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slider.title)
                                .font(.subheadline.weight(.semibold))
                            Text("\(slider.commandPrefix)\(Int(slider.value.rounded()))")
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Text("\(Int(slider.value.rounded()))\(slider.unit)")
                            .font(.title3.monospacedDigit().weight(.bold))
                            .foregroundColor(.accentColor)
                    }

                    Slider(
                        value: Binding(
                            get: { slider.value },
                            set: { client.updateSlider(id: slider.id, newValue: $0, forceSend: false) }
                        ),
                        in: slider.minValue...slider.maxValue,
                        step: 1,
                        onEditingChanged: { editing in
                            if !editing {
                                client.updateSlider(id: slider.id, newValue: slider.value, forceSend: true)
                            }
                        }
                    )

                    HStack(spacing: 8) {
                        presetStepButton("0\(slider.unit)", target: slider.minValue, slider: slider)
                        presetStepButton("\(Int(((slider.minValue + slider.maxValue) / 2).rounded()))\(slider.unit)", target: (slider.minValue + slider.maxValue) / 2, slider: slider)
                        presetStepButton("\(Int(slider.maxValue))\(slider.unit)", target: slider.maxValue, slider: slider)
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var macrosSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lệnh gửi nhanh (Macros)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    showAddMacroSheet = true
                } label: {
                    Label("Thêm", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
            }

            LazyVGrid(columns: switchColumns, spacing: 10) {
                ForEach(client.macros) { macro in
                    Button {
                        client.sendRawCommand(macro.command)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(macro.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(macro.isDanger ? .red : .primary)
                            Text(macro.command)
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            client.macros.removeAll { $0.id == macro.id }
                        } label: {
                            Label("Xóa nút lệnh", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func presetStepButton(_ title: String, target: Double, slider: SliderControlItem) -> some View {
        Button(title) {
            client.updateSlider(id: slider.id, newValue: target, forceSend: true)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
    }
}

private struct SwitchEditorSheet: View {
    @State var item: SwitchControlItem
    let onSave: (SwitchControlItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin hiển thị") {
                    TextField("Tên công tắc", text: $item.title)
                    TextField("Mô tả chân GPIO", text: $item.subtitle)
                }
                Section("Chuỗi lệnh UART gửi tới STM32") {
                    TextField("Lệnh khi BẬT (ON)", text: $item.onCommand)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Lệnh khi TẮT (OFF)", text: $item.offCommand)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Sửa công tắc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Lưu") {
                        onSave(item)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
