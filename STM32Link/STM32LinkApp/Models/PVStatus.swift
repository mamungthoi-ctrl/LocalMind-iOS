import Foundation

/// Giai doan sac cua firmware (charger.h: OFF, BULK, ABSORB, FLOAT).
enum ChargeStage: String, CaseIterable, Identifiable {
    case off = "OFF"
    case bulk = "BULK"
    case absorb = "ABSORB"
    case float = "FLOAT"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Tắt (chờ nắng)"
        case .bulk: return "Sạc dòng lớn (MPPT)"
        case .absorb: return "Hấp thụ 14,4 V"
        case .float: return "Duy trì 13,6 V"
        }
    }
}

/// Mot dong trang thai board sac PV (B-G474E-DPOW1), firmware main.c `log_status()`,
/// USART3 qua cong COM ao cua ST-LINK, 115200 bps, 1 dong moi giay:
/// `Vpv=5720mV Ipv=280mA Ppv=1600mW d=2404 Vbat=11420mV BULK SOC=0 SAFE=0x00 G=699W/m2 | SW1=0 NA1=0 VR=0 | OUT(PA4=0 PA5=1 PA6=0 PC0=1)`
struct PVStatus: Identifiable {
    let id = UUID()
    var timestamp: Date
    var vpv: Double        // V, PA1
    var ipv: Double        // A, PA2
    var ppv: Double        // W
    var d: Int             // 0...4095 (P&O), duty = d / 4095
    var vbat: Double       // V, PA3
    var stage: ChargeStage
    var soc: Int           // %
    var safe: Int          // bit loi an toan
    var g: Int             // W/m2, PF0
    var sw1: Bool          // PC1 - kich tay ALARM
    var na1: Bool          // PF1 - kich tay BAT_LOW
    var vr: Bool           // PC9 - VR5k ep PV_OK
    var alarm: Bool        // PA4
    var batLow: Bool       // PA5 -> PLC I0.0
    var batFull: Bool      // PA6 -> PLC I0.1
    var pvOK: Bool         // PC0 -> PLC I0.2

    var dutyPercent: Double { Double(d) / 4095.0 * 100.0 }
    var isCharging: Bool { stage != .off }

    /// Tra ve nil neu dong khong phai dong trang thai cua board sac PV.
    static func parse(_ line: String, at time: Date = Date()) -> PVStatus? {
        guard let vpvMv = number("Vpv", in: line), let vbatMv = number("Vbat", in: line) else { return nil }
        let stageWord = capture(#"\b(OFF|BULK|ABSORB|FLOAT)\b"#, in: line) ?? "OFF"
        let safeHex = capture(#"SAFE=0x([0-9A-Fa-f]{1,2})"#, in: line) ?? "0"
        let flag = { (key: String) -> Bool in (number(key, in: line) ?? 0) != 0 }
        return PVStatus(
            timestamp: time,
            vpv: Double(vpvMv) / 1000.0,
            ipv: Double(number("Ipv", in: line) ?? 0) / 1000.0,
            ppv: Double(number("Ppv", in: line) ?? 0) / 1000.0,
            d: number("d", in: line) ?? 0,
            vbat: Double(vbatMv) / 1000.0,
            stage: ChargeStage(rawValue: stageWord) ?? .off,
            soc: number("SOC", in: line) ?? 0,
            safe: Int(safeHex, radix: 16) ?? 0,
            g: number("G", in: line) ?? 0,
            sw1: flag("SW1"), na1: flag("NA1"), vr: flag("VR"),
            alarm: flag("PA4"), batLow: flag("PA5"), batFull: flag("PA6"), pvOK: flag("PC0")
        )
    }

    /// `KEY=123` dung rieng (dau dong, sau khoang trang, `(` hoac `|`), de `d=` khong khop nham trong khoa khac.
    private static func number(_ key: String, in line: String) -> Int? {
        capture(#"(?:^|[\s(|])"# + NSRegularExpression.escapedPattern(for: key) + #"=(\d+)"#, in: line).flatMap { Int($0) }
    }

    private static func capture(_ pattern: String, in line: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: line) else { return nil }
        return String(line[r])
    }
}

/// Cac bit SAFE trong main.c (FAULT_VDD_LOW, FAULT_VIN_OVP, FAULT_VBAT_OVP, FAULT_STARTUP).
struct SafeFlag: Identifiable {
    let bit: Int
    let text: String
    var id: Int { bit }

    static let all: [SafeFlag] = [
        SafeFlag(bit: 0x01, text: "VDD nuôi chip < 2,9 V (PVD)"),
        SafeFlag(bit: 0x02, text: "Quá áp tấm pin: U_PV > 9,5 V"),
        SafeFlag(bit: 0x04, text: "Quá áp ắc quy: V_bat > 14,8 V"),
        SafeFlag(bit: 0x08, text: "Khóa khởi động 1,5 s")
    ]
}

/// Nguong trong firmware (charger.h, main.c) - dung de ve vach tren do thi va bang tham chieu.
enum PVLimits {
    static let vAbs = 14.40, vFloat = 13.60, vRebulk = 12.60, vLow = 11.50, vCrit = 10.50, vbatOvp = 14.80
    static let pvStart = 5.0, pvStop = 4.0, vinOvp = 9.5
    static let socLow = 30, socLowClear = 40, socFullClear = 90
    static let pRated = 15.0, gSTC = 1000.0
}

enum PVEventLevel {
    case info, warning, alarm
}

struct PVEvent: Identifiable {
    let id = UUID()
    let time: Date
    let level: PVEventLevel
    let text: String
}
