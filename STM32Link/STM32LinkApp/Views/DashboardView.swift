import SwiftUI
import Charts

/// Dashboard board sac ac quy PV (B-G474E-DPOW1): so do khoi, ac quy, so lieu, do thi 3 phut.
struct DashboardView: View {
    @ObservedObject var client: STM32Client
    @Binding var selectedTab: Int
    @State private var metric: PVChartMetric = .ppv

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    connectionBannerCard
                    if let s = client.pv {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            alertBanner(s, now: ctx.date)
                        }
                        flowCard(s)
                        batteryCard(s)
                        metricsGrid(s)
                        chartCard
                    } else {
                        emptyCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Sạc ắc quy PV")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !client.pvHistory.isEmpty {
                        Button {
                            client.clearTelemetry()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("Xóa dữ liệu biểu đồ")
                    }
                }
            }
        }
    }

    // MARK: - Ket noi

    private var connectionBannerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle().fill(statusColor).frame(width: 11, height: 11)
                VStack(alignment: .leading, spacing: 2) {
                    Text(client.connectionState.label).font(.subheadline.weight(.semibold))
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
                Button("Cấu hình COM →") { selectedTab = 3 }
                    .font(.caption.weight(.semibold))
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Canh bao

    private func alertLines(_ s: PVStatus, now: Date) -> [(String, Color)] {
        var out: [(String, Color)] = []
        if client.pvIsStale(at: now) {
            out.append(("Mất dữ liệu: quá 3 s không nhận được dòng trạng thái từ board", PVColor.warn))
        }
        for flag in SafeFlag.all where flag.bit != 0x08 && (s.safe & flag.bit) != 0 {
            out.append(("LỖI AN TOÀN: \(flag.text) – đã cắt PWM", PVColor.bad))
        }
        if s.alarm { out.append(("ALARM (PA4) đang bật – đèn đỏ", PVColor.bad)) }
        if s.batLow { out.append(("Ắc quy yếu: BAT_LOW (PA5) → PLC I0.0 = 1", PVColor.warn)) }
        return out
    }

    @ViewBuilder
    private func alertBanner(_ s: PVStatus, now: Date) -> some View {
        let lines = alertLines(s, now: now)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines.indices, id: \.self) { i in
                    Label(lines[i].0, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(lines[i].1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(lines[0].1, lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: - So do khoi: tam pin -> boost -> ac quy

    private func flowCard(_ s: PVStatus) -> some View {
        let flowing = s.isCharging && s.ppv > 0.05
        let panel = node("sun.max.fill", "Tấm pin 6 V – 15 W",
                         "U = \(vn(s.vpv, 2)) V · I = \(vn(s.ipv, 2)) A",
                         s.pvOK ? "Có nắng (PV_OK)" : "Trời tối", active: s.pvOK)
        let boost = node("bolt.fill", "Mạch boost MPPT (P&O)",
                         "d = \(s.d) (\(vn(s.dutyPercent, 1)) %)",
                         s.isCharging ? "P = \(vn(s.ppv, 2)) W" : "Tắt – chờ U_oc ≥ 5 V trong 3 s", active: flowing)
        let battery = node("battery.75", "Ắc quy AGM 12 V – 15 Ah",
                           "V_bat = \(vn(s.vbat, 2)) V",
                           "SOC \(s.soc) % · \(s.stage.rawValue)", active: flowing)
        return PVCard(title: "Sơ đồ khối hệ thống", trailing: "1 dòng/giây qua ST-LINK") {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    panel; arrow("arrow.right", flowing); boost; arrow("arrow.right", flowing); battery
                }
                VStack(spacing: 6) {
                    panel; arrow("arrow.down", flowing); boost; arrow("arrow.down", flowing); battery
                }
            }
        }
    }

    private func node(_ icon: String, _ title: String, _ line1: String, _ line2: String, active: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(active ? PVColor.energy : .secondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.bold))
                Text(line1).font(.caption.monospacedDigit())
                Text(line2).font(.caption).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemGroupedBackground))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(active ? PVColor.energy : Color(.separator), lineWidth: active ? 1.5 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func arrow(_ name: String, _ flowing: Bool) -> some View {
        Image(systemName: name)
            .font(.subheadline.weight(.bold))
            .foregroundColor(flowing ? PVColor.energy : Color(.tertiaryLabel))
    }

    // MARK: - Ac quy

    private func batteryCard(_ s: PVStatus) -> some View {
        PVCard(title: "Ắc quy", trailing: "AGM 12 V – 15 Ah · Yamato 6-FM-15") {
            HStack(alignment: .firstTextBaseline) {
                Text("\(s.soc)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundColor(PVColor.soc(s.soc))
                Text("% SOC").font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
                Spacer()
                Text(vn(s.vbat, 2)).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                Text("V").font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
            }
            ProgressView(value: Double(min(max(s.soc, 0), 100)), total: 100)
                .tint(PVColor.soc(s.soc))
            Text("SOC tính theo áp nghỉ, giữ nguyên khi đang sạc · BAT_LOW ≤ \(PVLimits.socLow) % · BAT_FULL xóa khi ≤ \(PVLimits.socFullClear) %")
                .font(.caption2)
                .foregroundColor(.secondary)
            HStack(spacing: 6) {
                ForEach(ChargeStage.allCases) { st in
                    Text(st.rawValue)
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(st == s.stage ? PVColor.stage(st) : Color(.tertiarySystemFill))
                        .foregroundColor(st == s.stage ? .white : .secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            Text("Giai đoạn: \(s.stage.label)").font(.caption).foregroundColor(.secondary)
        }
    }

    // MARK: - So lieu

    private func metricsGrid(_ s: PVStatus) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            MetricTile(title: "U_PV (PA1)", value: vn(s.vpv, 2), unit: "V", icon: "bolt.fill")
            MetricTile(title: "I_PV (PA2)", value: vn(s.ipv, 3), unit: "A", icon: "waveform.path.ecg")
            MetricTile(title: "P_PV = U·I", value: vn(s.ppv, 2), unit: "W", icon: "sun.max.fill")
            MetricTile(title: "Bức xạ G (PF0)", value: "\(s.g)", unit: "W/m²", icon: "sun.haze.fill")
            MetricTile(title: "V_bat (PA3)", value: vn(s.vbat, 2), unit: "V", icon: "battery.75")
            MetricTile(title: "d (P&O)", value: "\(s.d)", unit: "/ 4095", icon: "slider.horizontal.3")
        }
    }

    // MARK: - Do thi 3 phut

    private var chartCard: some View {
        let data = client.pvHistory
        let end = data.last?.timestamp ?? Date()
        let values = data.map { metric.value($0) }
        let lo = min(metric.domain.lowerBound, (values.min() ?? metric.domain.lowerBound) - metric.pad)
        let hi = max(metric.domain.upperBound, (values.max() ?? metric.domain.upperBound) + metric.pad)
        return PVCard(title: metric.title, trailing: "cửa sổ 3 phút · \(data.count) mẫu") {
            Picker("Đại lượng", selection: $metric) {
                ForEach(PVChartMetric.allCases) { m in Text(m.short).tag(m) }
            }
            .pickerStyle(.segmented)

            Chart {
                ForEach(data) { s in
                    LineMark(x: .value("Thời gian", s.timestamp), y: .value(metric.short, metric.value(s)))
                        .foregroundStyle(PVColor.energy)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.monotone)
                }
                ForEach(metric.rules) { r in
                    RuleMark(y: .value("Ngưỡng", r.value))
                        .foregroundStyle(r.color.opacity(0.8))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .annotation(position: .top, alignment: .leading) {
                            Text(r.label).font(.system(size: 9)).foregroundColor(.secondary)
                        }
                }
            }
            .chartXScale(domain: end.addingTimeInterval(-180)...end)
            .chartYScale(domain: lo...hi)
            .chartXAxis {
                AxisMarks(values: .stride(by: .minute)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .frame(height: 210)

            if let mn = values.min(), let mx = values.max(), !values.isEmpty {
                let avg = values.reduce(0, +) / Double(values.count)
                HStack {
                    Text("Nhỏ nhất \(vn(mn, metric.digits))")
                    Spacer()
                    Text("Trung bình \(vn(avg, metric.digits))")
                    Spacer()
                    Text("Lớn nhất \(vn(mx, metric.digits)) \(metric.unit)")
                }
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Chua co du lieu

    private var emptyCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "sun.max.trianglebadge.exclamationmark")
                .font(.system(size: 42))
                .foregroundColor(.accentColor)
            Text("Chưa có dữ liệu từ board sạc PV").font(.headline)
            Text("1. Chạy server.py trên laptop, nối iPhone qua Hotspot.\n2. Tab Kết nối → chọn cổng COM của ST-LINK (STLink Virtual COM Port), 115200 bps → Mở cổng COM.\n3. Board B-G474E-DPOW1 gửi 1 dòng trạng thái mỗi giây:\nVpv=…mV Ipv=…mA Ppv=…mW d=… Vbat=…mV BULK SOC=… SAFE=0x00 G=…W/m2")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.leading)
            HStack(spacing: 10) {
                Button { selectedTab = 3 } label: { Label("Mở cài đặt Kết nối", systemImage: "wifi") }
                    .buttonStyle(.borderedProminent)
                if client.connectionState.isConnected && !client.serialConnected {
                    Button {
                        client.openSerialPort(port: "MOCK", baudrate: 115200, mock: true)
                    } label: {
                        Label("Giả lập board", systemImage: "play.fill")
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
        if !client.connectionState.isConnected { return "Board: chưa kết nối Server" }
        if client.serialConnected {
            if client.isMockMode { return "Board: chế độ giả lập (Mock @ \(client.activeBaudrate))" }
            return "Board: \(client.activeComPort) @ \(client.activeBaudrate) bps"
        }
        return "Board: chưa mở cổng COM trên Laptop"
    }
}

/// Dai luong ve do thi, thang do va vach nguong giong HMI CubeMonitor.
enum PVChartMetric: String, CaseIterable, Identifiable {
    case vpv, ipv, ppv, g, vbat, soc

    var id: String { rawValue }

    var short: String {
        switch self {
        case .vpv: return "U_PV"
        case .ipv: return "I_PV"
        case .ppv: return "P_PV"
        case .g: return "G"
        case .vbat: return "V_bat"
        case .soc: return "SOC"
        }
    }

    var title: String {
        switch self {
        case .vpv: return "Điện áp tấm pin U_PV (V)"
        case .ipv: return "Dòng điện tấm pin I_PV (A)"
        case .ppv: return "Công suất tấm pin P_PV (W)"
        case .g: return "Bức xạ mặt trời G (W/m²)"
        case .vbat: return "Điện áp ắc quy V_bat (V)"
        case .soc: return "Trạng thái sạc SOC (%)"
        }
    }

    var unit: String {
        switch self {
        case .vpv, .vbat: return "V"
        case .ipv: return "A"
        case .ppv: return "W"
        case .g: return "W/m²"
        case .soc: return "%"
        }
    }

    var digits: Int {
        switch self {
        case .vpv, .vbat, .ppv: return 2
        case .ipv: return 3
        case .g, .soc: return 0
        }
    }

    var domain: ClosedRange<Double> {
        switch self {
        case .vpv: return 0...10
        case .ipv: return 0...3
        case .ppv: return 0...20
        case .g: return 0...1200
        case .vbat: return 11...15
        case .soc: return 0...100
        }
    }

    /// Le them khi du lieu vuot thang mac dinh.
    var pad: Double {
        switch self {
        case .vbat: return 0.2
        case .g: return 50
        default: return 0
        }
    }

    func value(_ s: PVStatus) -> Double {
        switch self {
        case .vpv: return s.vpv
        case .ipv: return s.ipv
        case .ppv: return s.ppv
        case .g: return Double(s.g)
        case .vbat: return s.vbat
        case .soc: return Double(s.soc)
        }
    }

    var rules: [PVRule] {
        switch self {
        case .vpv:
            return [PVRule(value: PVLimits.vinOvp, label: "V_IN,OVP 9,5 V", color: PVColor.bad),
                    PVRule(value: PVLimits.pvStart, label: "V_START 5 V", color: .gray),
                    PVRule(value: PVLimits.pvStop, label: "V_STOP 4 V", color: .gray)]
        case .ipv:
            return []
        case .ppv:
            return [PVRule(value: PVLimits.pRated, label: "P_đm 15 W", color: .gray)]
        case .g:
            return [PVRule(value: PVLimits.gSTC, label: "G_STC 1000", color: .gray)]
        case .vbat:
            return [PVRule(value: PVLimits.vbatOvp, label: "V_OVP 14,8", color: PVColor.bad),
                    PVRule(value: PVLimits.vAbs, label: "V_ABS 14,4", color: PVColor.good),
                    PVRule(value: PVLimits.vFloat, label: "V_FLOAT 13,6", color: PVColor.warn),
                    PVRule(value: PVLimits.vRebulk, label: "V_REBULK 12,6", color: .gray),
                    PVRule(value: PVLimits.vLow, label: "V_LOW 11,5", color: PVColor.bad)]
        case .soc:
            return [PVRule(value: Double(PVLimits.socFullClear), label: "SOC_FULL 90 %", color: PVColor.good),
                    PVRule(value: Double(PVLimits.socLow), label: "SOC_LOW 30 %", color: PVColor.bad)]
        }
    }
}

struct PVRule: Identifiable {
    let value: Double
    let label: String
    let color: Color
    var id: String { label }
}
