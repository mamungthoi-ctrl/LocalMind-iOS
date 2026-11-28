import SwiftUI

struct ConnectionView: View {
    @ObservedObject var client: STM32Client

    @State private var selectedPort = ""
    @State private var selectedBaudrate = 115200

    private let baudrates = [9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600]

    var body: some View {
        NavigationStack {
            Form {
                serverAddressSection
                hotspotQuickPresetsSection
                laptopSerialControlSection
                architectureGuideSection
            }
            .navigationTitle("Kết nối Hotspot & COM")
            .onChange(of: client.availablePorts) { ports in
                if selectedPort.isEmpty || !ports.contains(selectedPort) {
                    selectedPort = ports.first ?? ""
                }
            }
            .onAppear {
                if selectedPort.isEmpty {
                    selectedPort = client.activeComPort.isEmpty ? (client.availablePorts.first ?? "") : client.activeComPort
                }
                selectedBaudrate = client.activeBaudrate
            }
        }
    }

    // MARK: - Sections

    private var serverAddressSection: some View {
        Section {
            HStack {
                Text("IP Laptop")
                Spacer()
                TextField("172.20.10.2", text: $client.config.host)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.decimalPad)
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
            }

            HStack {
                Text("Cổng (Port)")
                Spacer()
                TextField("8765", value: $client.config.port, format: .number.grouping(.never))
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.numberPad)
                    .font(.body.monospaced())
            }

            Toggle("Tự động kết nối lại khi rớt mạng", isOn: $client.config.autoReconnect)

            HStack {
                Button {
                    if client.connectionState.isConnected {
                        client.disconnect()
                    } else {
                        client.connect()
                    }
                } label: {
                    HStack {
                        Spacer()
                        Label(
                            client.connectionState.isConnected ? "Ngắt kết nối Server" : "Kết nối tới Laptop Server",
                            systemImage: client.connectionState.isConnected ? "wifi.slash" : "wifi"
                        )
                        .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .tint(client.connectionState.isConnected ? .red : .accentColor)
            }
        } header: {
            Text("Python Server trên Laptop (WebSocket)")
        } footer: {
            Text("Trạng thái hiện tại: \(client.connectionState.label)")
        }
    }

    private var hotspotQuickPresetsSection: some View {
        Section {
            Button {
                client.config.host = "172.20.10.2"
                client.config.port = 8765
            } label: {
                HStack {
                    Label("iPhone phát Hotspot cho Laptop", systemImage: "personalhotspot")
                    Spacer()
                    Text("172.20.10.2")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }
            }

            Button {
                client.config.host = "192.168.137.1"
                client.config.port = 8765
            } label: {
                HStack {
                    Label("Laptop Windows phát Mobile Hotspot", systemImage: "laptopcomputer")
                    Spacer()
                    Text("192.168.137.1")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("Điền nhanh IP Hotspot phổ biến")
        } footer: {
            Text("Khi chạy `server.py` trên Laptop, màn hình console sẽ in ra chính xác địa chỉ IP để bạn nhập vào ô IP Laptop.")
        }
    }

    private var laptopSerialControlSection: some View {
        Section {
            HStack {
                Text("Trạng thái COM")
                Spacer()
                if client.serialConnected {
                    Text(client.isMockMode ? "Giả lập STM32" : "\(client.activeComPort) @ \(client.activeBaudrate)")
                        .font(.subheadline.monospaced().weight(.semibold))
                        .foregroundColor(.green)
                } else {
                    Text("Đang đóng")
                        .foregroundColor(.secondary)
                }
            }

            HStack {
                Picker("Cổng COM trên Laptop", selection: $selectedPort) {
                    if client.availablePorts.isEmpty {
                        Text("Chưa tìm thấy cổng COM").tag("")
                    } else {
                        ForEach(client.availablePorts, id: \.self) { port in
                            Text(port).tag(port)
                        }
                    }
                }
            }
            .disabled(!client.connectionState.isConnected)

            Picker("Baudrate UART", selection: $selectedBaudrate) {
                ForEach(baudrates, id: \.self) { rate in
                    Text("\(rate) bps").tag(rate)
                }
            }
            .disabled(!client.connectionState.isConnected)

            Button {
                client.requestPortList()
            } label: {
                Label("Làm mới danh sách cổng COM", systemImage: "arrow.clockwise")
            }
            .disabled(!client.connectionState.isConnected)

            if client.serialConnected {
                Button(role: .destructive) {
                    client.closeSerialPort()
                } label: {
                    Label("Đóng cổng COM / Dừng giả lập", systemImage: "stop.circle.fill")
                }
            } else {
                Button {
                    client.openSerialPort(port: selectedPort, baudrate: selectedBaudrate, mock: false)
                } label: {
                    Label("Mở cổng COM kết nối STM32", systemImage: "cable.connector")
                }
                .disabled(!client.connectionState.isConnected || selectedPort.isEmpty)

                Button {
                    client.openSerialPort(port: "MOCK", baudrate: selectedBaudrate, mock: true)
                } label: {
                    Label("Giả lập board sạc PV (test không cần mạch)", systemImage: "waveform.badge.plus")
                }
                .disabled(!client.connectionState.isConnected)
            }
        } header: {
            Text("Điều khiển cổng COM / UART trên Laptop")
        } footer: {
            Text("Board B-G474E-DPOW1: chọn cổng COM của ST-LINK (\"STMicroelectronics STLink Virtual COM Port\" trong Device Manager), 115200 bps. Firmware gửi 1 dòng trạng thái mỗi giây; cổng này chạy song song được với STM32CubeMonitor.")
        }
    }

    private var architectureGuideSection: some View {
        Section("Sơ đồ kết nối hệ thống") {
            VStack(alignment: .leading, spacing: 6) {
                Text("[ Tấm pin ] → [ B-G474E-DPOW1 ] → [ Ắc quy 12 V ]")
                Text("                   │ USB ST-LINK (COM, 115200)")
                Text("                   ▼")
                Text("            [ Laptop: server.py ]")
                Text("                   ▲ Hotspot / Wi-Fi (WebSocket 8765)")
                Text("                   ▼")
                Text("            [ App STM32Link (iPhone) ]")
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundColor(.secondary)
            .padding(.vertical, 4)
        }
    }
}
