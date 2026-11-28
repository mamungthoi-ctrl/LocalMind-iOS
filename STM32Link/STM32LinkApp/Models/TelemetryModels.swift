import Foundation

struct SensorPoint: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let value: Double
}

struct SensorChannel: Identifiable {
    let id: String // Normalized key e.g. "TEMP"
    var displayName: String
    var unit: String
    var icon: String
    var latestValue: Double
    var minValue: Double
    var maxValue: Double
    var history: [SensorPoint]
    var lastUpdated: Date

    var formattedValue: String {
        if abs(latestValue.rounded() - latestValue) < 0.001 {
            return String(format: "%.0f", latestValue)
        }
        return String(format: "%.2f", latestValue)
    }
}

enum TerminalDirection: String {
    case rx = "RX"
    case tx = "TX"
    case sys = "SYS"
    case err = "ERR"
}

struct TerminalEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let direction: TerminalDirection
    let text: String
}

enum LineEndingOption: String, CaseIterable, Identifiable, Codable {
    case lf = "\\n (LF)"
    case crlf = "\\r\\n (CRLF)"
    case none = "Không thêm"

    var id: String { rawValue }

    var suffix: String {
        switch self {
        case .lf: return "\n"
        case .crlf: return "\r\n"
        case .none: return ""
        }
    }
}

struct ServerConnectionConfig: Codable, Equatable {
    var host: String
    var port: Int
    var autoReconnect: Bool
    var lineEnding: LineEndingOption

    static let `default` = ServerConnectionConfig(
        host: "172.20.10.2",
        port: 8765,
        autoReconnect: true,
        lineEnding: .lf
    )
}
