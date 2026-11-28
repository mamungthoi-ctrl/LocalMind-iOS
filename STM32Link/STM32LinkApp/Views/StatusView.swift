import SwiftUI

/// Man hinh chi doc: relay gui PLC, ngo vao kich tay, bit bao ve SAFE, nguong sac va su kien.
/// Firmware board sac PV chi gui du lieu (khong nhan lenh UART), nen khong co nut dieu khien.
struct StatusView: View {
    @ObservedObject var client: STM32Client

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let s = client.pv {
                        relayCard(s)
                        inputCard(s)
                        safetyCard(s)
                    } else {
                        PVCard(title: "Chưa có dữ liệu") {
                            Text("Mở cổng COM của ST-LINK ở tab Kết nối để xem trạng thái relay, ngõ vào và bảo vệ.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    limitsCard
                    eventsCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Bảo vệ & PLC")
        }
    }

    // MARK: - Relay -> PLC

    private func relayCard(_ s: PVStatus) -> some View {
        PVCard(title: "Ngõ ra relay → PLC S7-1200", trailing: "relay = kích tay OR tự động") {
            relayRow("PA4", "ALARM", "— (đèn đỏ)", isOn: s.alarm, manual: s.sw1, manualName: "SW1", color: PVColor.bad)
            Divider()
            relayRow("PA5", "BAT_LOW", "I0.0", isOn: s.batLow, manual: s.na1, manualName: "NA1", color: PVColor.warn)
            Divider()
            relayRow("PA6", "BAT_FULL", "I0.1", isOn: s.batFull, manual: false, manualName: nil, color: PVColor.energy)
            Divider()
            relayRow("PC0", "PV_OK", "I0.2", isOn: s.pvOK, manual: s.vr, manualName: "VR5k", color: PVColor.good)
        }
    }

    private func relayRow(_ pin: String, _ name: String, _ plc: String, isOn: Bool, manual: Bool, manualName: String?, color: Color) -> some View {
        var source = ""
        if isOn {
            if manual, let m = manualName { source = " · kích tay \(m)" } else { source = " · tự động" }
        }
        return HStack {
            Text(pin).font(.subheadline.monospaced().weight(.bold)).frame(width: 42, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.monospaced())
                Text("PLC: \(plc)\(source)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            OnOffPill(isOn: isOn, onColor: color)
        }
    }

    // MARK: - Ngo vao kich tay

    private func inputCard(_ s: PVStatus) -> some View {
        PVCard(title: "Ngõ vào kích tay", trailing: "giữ nguyên dây theo yêu cầu GVHD") {
            inputRow("SW1", "PC1", "kích tay ALARM (PA4)", s.sw1)
            Divider()
            inputRow("NA1", "PF1", "kích tay BAT_LOW (PA5)", s.na1)
            Divider()
            inputRow("VR5k", "PC9", "ép PV_OK (PC0)", s.vr)
        }
    }

    private func inputRow(_ name: String, _ pin: String, _ role: String, _ on: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(name) · \(pin)").font(.subheadline.weight(.semibold))
                Text(role).font(.caption2).foregroundColor(.secondary)
            }
            Spacer()
            OnOffPill(isOn: on, onText: "1", offText: "0", onColor: PVColor.warn)
        }
    }

    // MARK: - Bao ve

    private func safetyCard(_ s: PVStatus) -> some View {
        PVCard(title: "Bảo vệ an toàn", trailing: String(format: "SAFE = 0x%02X", s.safe)) {
            ForEach(SafeFlag.all) { flag in
                let on = (s.safe & flag.bit) != 0
                HStack {
                    Text(String(format: "0x%02X", flag.bit)).font(.caption.monospaced()).foregroundColor(.secondary)
                    Text(flag.text).font(.subheadline)
                    Spacer()
                    OnOffPill(isOn: on, onText: flag.bit == 0x08 ? "ĐANG KHÓA" : "LỖI", offText: "Bình thường",
                              onColor: flag.bit == 0x08 ? PVColor.warn : PVColor.bad)
                }
            }
            Text("Lỗi tự phục hồi khi VDD, U_PV, V_bat an toàn liên tục 3 s. Sau khi cấp nguồn, công suất bị khóa 1,5 s.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Nguong sac

    private var limitsCard: some View {
        let rows: [(String, String)] = [
            ("V_ABS hấp thụ", "14,40 V"), ("V_FLOAT duy trì", "13,60 V"), ("V_REBULK sạc lại", "< 12,60 V (10 phút)"),
            ("V_LOW (30 s) → BAT_LOW", "< 11,50 V"), ("V_CRIT → ALARM", "< 10,50 V"), ("Quá áp ắc quy", "> 14,80 V"),
            ("V_START (3 s) / V_STOP", "≥ 5,0 V / < 4,0 V"), ("Quá áp tấm pin", "> 9,5 V"),
            ("BAT_LOW bật / tắt", "SOC ≤ 30 % / ≥ 40 %"), ("Hấp thụ đủ → BAT_FULL", "2 giờ"),
            ("MPPT", "P&O, Δd = 10, d₀ = 2000, d ≤ 3276")
        ]
        return PVCard(title: "Ngưỡng sạc trong firmware", trailing: "charger.h · mppt.h") {
            ForEach(rows.indices, id: \.self) { i in
                HStack {
                    Text(rows[i].0).font(.caption)
                    Spacer()
                    Text(rows[i].1).font(.caption.monospacedDigit().weight(.semibold))
                }
            }
        }
    }

    // MARK: - Su kien

    private var eventsCard: some View {
        PVCard(title: "Sự kiện", trailing: "\(client.pvEvents.count) mục") {
            if client.pvEvents.isEmpty {
                Text("Chưa có sự kiện.").font(.caption).foregroundColor(.secondary)
            } else {
                ForEach(client.pvEvents.prefix(50)) { e in
                    HStack(alignment: .top, spacing: 8) {
                        Text(Self.timeFormatter.string(from: e.time))
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                        Circle().fill(color(e.level)).frame(width: 7, height: 7).padding(.top, 5)
                        Text(e.text).font(.caption)
                        Spacer(minLength: 0)
                    }
                }
                Button(role: .destructive) {
                    client.clearEvents()
                } label: {
                    Label("Xóa danh sách", systemImage: "trash").font(.caption)
                }
            }
        }
    }

    private func color(_ level: PVEventLevel) -> Color {
        switch level {
        case .info: return .gray
        case .warning: return PVColor.warn
        case .alarm: return PVColor.bad
        }
    }
}
