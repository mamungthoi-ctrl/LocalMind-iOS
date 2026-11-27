import SwiftUI
import Charts

struct DashboardView: View {
    @ObservedObject var client: STM32Client
    @Binding var selectedTab: Int

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    connectionBannerCard

                    if client.sensorOrder.isEmpty {
                        emptyTelemetryCard
                    } else {
                        sensorCardsGrid
                        realtimeChartCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("STM32 Dashboard")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if !client.sensorOrder.isEmpty {
                        Button {
                            client.clearTelemetry()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("Xóa dữ liệu biểu đồ")
                    }
                    Button {
                        client.sendRawCommand("READ_ALL")
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(!client.connectionState.isConnected)
                    .accessibilityLabel("Yêu cầu đọc cảm biến")
                }
            }
        }
    }

    // MARK: - Subviews

    private var connectionBannerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 11, height: 11)

                VStack(alignment: .leading, spacing: 2) {
                    Text(client.connectionState.label)
                        .font(.subheadline.weight(.semibold))
                    Text("\(client.config.host):\(client.config.port)")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }

                Spacer()

                if let ping = client.latencyMs, client.connectionState.isConnected {
                    Text("\(ping) ms")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.15))
                        .foregroundColor(.green)
                        .clipShape(Capsule())
                }

                Button(client.connectionState.isConnected ? "Ngắt" : "Kết nối") {
                    if client.connectionState.isConnected {
                        client.disconnect()
                    } else {
                        client.connect()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(client.connectionState.isConnected ? .red : .accentColor)
                .controlSize(.small)
            }

            Divider()

            HStack {
                Label(serialStatusText, systemImage: client.isMockMode ? "waveform.circle.fill" : "cable.connector")
                    .font(.caption.weight(.medium))
                    .foregroundColor(client.serialConnected ? .primary : .secondary)
                Spacer()
                Button("Cấu hình COM →") {
                    selectedTab = 3
                }
                .font(.caption.weight(.semibold))
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var emptyTelemetryCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "cpu")
                .font(.system(size: 42))
                .foregroundColor(.accentColor)

            Text("Chưa có dữ liệu cảm biến")
                .font(.headline)

            Text("Kết nối tới Laptop Python Server qua Hotspot, sau đó STM32 chỉ cần gửi UART dạng:\nTEMP=28.5,HUM=64.0,VOLT=3.31\nhoặc JSON {\"temp\":28.5,\"rpm\":1200}")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button {
                    selectedTab = 3
                } label: {
                    Label("Mở cài đặt Kết nối", systemImage: "wifi")
                }
                .buttonStyle(.borderedProminent)

                if client.connectionState.isConnected && !client.serialConnected {
                    Button {
                        client.openSerialPort(port: "MOCK", baudrate: 115200, mock: true)
                    } label: {
                        Label("Chạy giả lập", systemImage: "play.fill")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var sensorCardsGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(client.sensorOrder, id: \.self) { key in
                if let channel = client.sensors[key] {
                    let isSelected = client.selectedChartKey == key
                    Button {
                        client.selectedChartKey = key
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: channel.icon)
                                    .font(.subheadline)
                                    .foregroundColor(.accentColor)
                                Text(channel.displayName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                Spacer()
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(channel.formattedValue)
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                if !channel.unit.isEmpty {
                                    Text(channel.unit)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(.secondary)
                                }
                            }

                            HStack {
                                Text(String(format: "Min %.1f", channel.minValue))
                                Spacer()
                                Text(String(format: "Max %.1f", channel.maxValue))
                            }
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundColor(.secondary)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var realtimeChartCard: some View {
        if let activeKey = client.selectedChartKey ?? client.sensorOrder.first,
           let channel = client.sensors[activeKey] {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Biểu đồ thời gian thực • \(channel.displayName)")
                            .font(.subheadline.weight(.semibold))
                        Text("Key UART: \(channel.id) • \(channel.history.count) mẫu gần nhất")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Text("\(channel.formattedValue) \(channel.unit)")
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundColor(.accentColor)
                }

                Chart(channel.history) { point in
                    AreaMark(
                        x: .value("Thời gian", point.timestamp),
                        y: .value(channel.displayName, point.value)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.32), Color.accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Thời gian", point.timestamp),
                        y: .value(channel.displayName, point.value)
                    )
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis(.hidden)
                .frame(height: 190)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: - Helpers

    private var statusColor: Color {
        switch client.connectionState {
        case .connected: return .green
        case .connecting: return .orange
        case .disconnected: return .gray
        case .failed: return .red
        }
    }

    private var serialStatusText: String {
        if !client.connectionState.isConnected {
            return "STM32 UART: Chưa kết nối Server"
        }
        if client.serialConnected {
            if client.isMockMode {
                return "STM32: Chế độ giả lập (Mock @ \(client.activeBaudrate))"
            }
            return "STM32: \(client.activeComPort) @ \(client.activeBaudrate) bps"
        }
        return "STM32 UART: Chưa mở cổng COM trên Laptop"
    }
}
