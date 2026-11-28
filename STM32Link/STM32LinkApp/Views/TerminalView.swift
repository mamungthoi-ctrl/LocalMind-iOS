import SwiftUI
import UIKit

struct TerminalView: View {
    @ObservedObject var client: STM32Client

    @State private var commandText = ""
    @State private var autoScroll = true
    @State private var copiedToast = false

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                toolbarStrip

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            if client.terminalEntries.isEmpty {
                                Text("Chưa có dữ liệu UART. Hãy kết nối tới Laptop Server và mở cổng COM của ST-LINK (115200 bps).\nFirmware board sạc PV chỉ gửi dữ liệu, lệnh gửi từ đây sẽ không có tác dụng.")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.gray)
                                    .padding(16)
                            } else {
                                ForEach(client.terminalEntries) { entry in
                                    HStack(alignment: .top, spacing: 6) {
                                        Text(Self.timeFormatter.string(from: entry.timestamp))
                                            .foregroundColor(.gray)
                                        Text(entry.direction.rawValue)
                                            .fontWeight(.bold)
                                            .foregroundColor(color(for: entry.direction))
                                            .frame(width: 28, alignment: .leading)
                                        Text(entry.text)
                                            .foregroundColor(textColor(for: entry.direction))
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .font(.system(size: 12, design: .monospaced))
                                    .id(entry.id)
                                }
                            }
                            Color.clear
                                .frame(height: 6)
                                .id("TERM_BOTTOM")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                    .background(Color(red: 0.06, green: 0.08, blue: 0.11))
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: client.terminalEntries.count) { _ in
                        if autoScroll {
                            proxy.scrollTo("TERM_BOTTOM", anchor: .bottom)
                        }
                    }
                }

                inputStrip
            }
            .navigationTitle("Serial Terminal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        let logDump = client.terminalEntries.map {
                            "[\(Self.timeFormatter.string(from: $0.timestamp))] \($0.direction.rawValue): \($0.text)"
                        }.joined(separator: "\n")
                        UIPasteboard.general.string = logDump
                        copiedToast = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                            copiedToast = false
                        }
                    } label: {
                        Image(systemName: copiedToast ? "checkmark" : "doc.on.doc")
                    }

                    Button(role: .destructive) {
                        client.clearTerminal()
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
    }

    private var toolbarStrip: some View {
        HStack(spacing: 12) {
            Picker("Ký tự cuối dòng", selection: $client.config.lineEnding) {
                ForEach(LineEndingOption.allCases) { opt in
                    Text(opt.rawValue).tag(opt)
                }
            }
            .pickerStyle(.menu)
            .font(.caption)

            Spacer()

            Toggle(isOn: $autoScroll) {
                Text("Tự cuộn")
                    .font(.caption)
            }
            .toggleStyle(.switch)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
        .overlay(Divider(), alignment: .bottom)
    }

    private var inputStrip: some View {
        HStack(spacing: 8) {
            TextField("Nhập lệnh UART gửi STM32 (vd: LED1=1)...", text: $commandText)
                .font(.system(.subheadline, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit(sendCurrentInput)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button(action: sendCurrentInput) {
                Image(systemName: "paperplane.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(10)
                    .background(commandText.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.accentColor)
                    .clipShape(Circle())
            }
            .disabled(commandText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .overlay(Divider(), alignment: .top)
    }

    private func sendCurrentInput() {
        let cmd = commandText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        client.sendRawCommand(cmd)
        commandText = ""
    }

    private func color(for dir: TerminalDirection) -> Color {
        switch dir {
        case .rx: return .green
        case .tx: return .cyan
        case .sys: return .yellow
        case .err: return .red
        }
    }

    private func textColor(for dir: TerminalDirection) -> Color {
        switch dir {
        case .rx: return Color(white: 0.93)
        case .tx: return Color(red: 0.65, green: 0.92, blue: 1.0)
        case .sys: return Color(red: 1.0, green: 0.9, blue: 0.55)
        case .err: return Color(red: 1.0, green: 0.55, blue: 0.55)
        }
    }
}
