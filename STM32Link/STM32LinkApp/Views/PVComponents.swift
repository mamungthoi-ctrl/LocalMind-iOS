import SwiftUI

/// Mau va thanh phan dung chung cho cac man hinh board sac PV.
enum PVColor {
    static let energy = Color(red: 0.12, green: 0.37, blue: 0.75)   // dong nang luong (giong HMI)
    static let good = Color(red: 0.06, green: 0.46, blue: 0.43)
    static let warn = Color(red: 0.71, green: 0.33, blue: 0.04)
    static let bad = Color(red: 0.75, green: 0.15, blue: 0.15)

    static func soc(_ soc: Int) -> Color {
        soc <= PVLimits.socLow ? bad : (soc < 70 ? warn : good)
    }

    static func stage(_ stage: ChargeStage) -> Color {
        switch stage {
        case .off: return .gray
        case .bulk: return energy
        case .absorb: return good
        case .float: return warn
        }
    }
}

struct PVCard<Content: View>: View {
    let title: String
    var trailing: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if let trailing {
                    Text(trailing).font(.caption2).foregroundColor(.secondary)
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Nhan BAT/TAT cho relay, ngo vao, co loi.
struct OnOffPill: View {
    let isOn: Bool
    var onText = "BẬT"
    var offText = "TẮT"
    var onColor: Color = PVColor.energy

    var body: some View {
        Text(isOn ? onText : offText)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(isOn ? onColor : Color(.tertiarySystemFill))
            .foregroundColor(isOn ? .white : .secondary)
            .clipShape(Capsule())
    }
}

/// O so lieu: ten, gia tri lon, don vi.
struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    var icon: String = "waveform"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(unit).font(.caption.weight(.semibold)).foregroundColor(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// So kieu Viet Nam: dau phay thap phan.
func vn(_ x: Double, _ digits: Int) -> String {
    String(format: "%.\(digits)f", x).replacingOccurrences(of: ".", with: ",")
}
