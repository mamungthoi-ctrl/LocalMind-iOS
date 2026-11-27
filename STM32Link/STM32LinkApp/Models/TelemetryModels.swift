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

struct SwitchControlItem: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var subtitle: String
    var icon: String
    var onCommand: String
    var offCommand: String
    var isOn: Bool

    init(
        id: UUID = UUID(),
        title: String,
        subtitle: String,
        icon: String,
        onCommand: String,
        offCommand: String,
        isOn: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.onCommand = onCommand
        self.offCommand = offCommand
        self.isOn = isOn
    }

    static let defaults: [SwitchControlItem] = [
        SwitchControlItem(title: "LED 1", subtitle: "PA5 / Onboard", icon: "lightbulb.fill", onCommand: "LED1=1", offCommand: "LED1=0"),
        SwitchControlItem(title: "LED 2", subtitle: "PC13 / Status", icon: "lightbulb.led.fill", onCommand: "LED2=1", offCommand: "LED2=0"),
        SwitchControlItem(title: "Relay 1", subtitle: "Tải đầu ra 1", icon: "powerplug.fill", onCommand: "RELAY1=1", offCommand: "RELAY1=0"),
        SwitchControlItem(title: "Relay 2", subtitle: "Tải đầu ra 2", icon: "bolt.circle.fill", onCommand: "RELAY2=1", offCommand: "RELAY2=0")
    ]
}

struct SliderControlItem: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var commandPrefix: String // e.g. "PWM1=" -> sends "PWM1=75"
    var unit: String
    var minValue: Double
    var maxValue: Double
    var value: Double

    init(
        id: UUID = UUID(),
        title: String,
        commandPrefix: String,
        unit: String = "%",
        minValue: Double = 0,
        maxValue: Double = 100,
        value: Double = 0
    ) {
        self.id = id
        self.title = title
        self.commandPrefix = commandPrefix
        self.unit = unit
        self.minValue = minValue
        self.maxValue = maxValue
        self.value = value
    }

    static let defaults: [SliderControlItem] = [
        SliderControlItem(title: "PWM Kênh 1 (Động cơ / Đèn)", commandPrefix: "PWM1=", unit: "%", minValue: 0, maxValue: 100, value: 0),
        SliderControlItem(title: "PWM Kênh 2 (Servo / Quạt)", commandPrefix: "PWM2=", unit: "°", minValue: 0, maxValue: 180, value: 90)
    ]
}

struct MacroButtonItem: Identifiable, Codable, Equatable {
    let id: UUID
    var label: String
    var command: String
    var isDanger: Bool

    init(id: UUID = UUID(), label: String, command: String, isDanger: Bool = false) {
        self.id = id
        self.label = label
        self.command = command
        self.isDanger = isDanger
    }

    static let defaults: [MacroButtonItem] = [
        MacroButtonItem(label: "Đọc cảm biến", command: "READ_ALL"),
        MacroButtonItem(label: "Trạng thái", command: "STATUS"),
        MacroButtonItem(label: "Ping STM32", command: "PING"),
        MacroButtonItem(label: "Reset mạch", command: "RESET", isDanger: true)
    ]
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
