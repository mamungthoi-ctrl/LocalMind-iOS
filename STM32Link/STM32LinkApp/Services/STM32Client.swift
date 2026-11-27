import Foundation
import Combine

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)

    var label: String {
        switch self {
        case .disconnected: return "Chưa kết nối"
        case .connecting: return "Đang kết nối..."
        case .connected: return "Đã kết nối Server"
        case .failed(let msg): return "Lỗi: \(msg)"
        }
    }

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

/// Manages realtime WebSocket communication with the Laptop Python Bridge Server
/// (`ws://<laptop-ip>:<port>/ws`), sensor telemetry history, terminal log, and remote COM port control.
@MainActor
final class STM32Client: ObservableObject {
    @Published var connectionState: ConnectionState = .disconnected
    @Published var config: ServerConnectionConfig {
        didSet { saveConfig() }
    }

    // Remote Laptop Serial Status
    @Published var serialConnected: Bool = false
    @Published var activeComPort: String = ""
    @Published var activeBaudrate: Int = 115200
    @Published var isMockMode: Bool = false
    @Published var availablePorts: [String] = []
    @Published var latencyMs: Int? = nil

    // Live Telemetry & Logs
    @Published var sensorOrder: [String] = []
    @Published var sensors: [String: SensorChannel] = [:]
    @Published var selectedChartKey: String? = nil
    @Published var terminalEntries: [TerminalEntry] = []

    // Persistent Controls
    @Published var switches: [SwitchControlItem] {
        didSet { saveJSON(switches, key: switchesKey) }
    }
    @Published var sliders: [SliderControlItem] {
        didSet { saveJSON(sliders, key: slidersKey) }
    }
    @Published var macros: [MacroButtonItem] {
        didSet { saveJSON(macros, key: macrosKey) }
    }

    private var webSocketTask: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private var pingTimer: Timer?
    private var reconnectTask: Task<Void, Never>?
    private var lastSliderSendTime: [UUID: Date] = [:]
    private var manuallyDisconnected = false

    private let configKey = "stm32link.config.v1"
    private let switchesKey = "stm32link.switches.v1"
    private let slidersKey = "stm32link.sliders.v1"
    private let macrosKey = "stm32link.macros.v1"

    private let maxHistoryPoints = 100
    private let maxTerminalLines = 400

    init() {
        self.config = Self.loadJSON(ServerConnectionConfig.self, key: "stm32link.config.v1") ?? .default
        self.switches = Self.loadJSON([SwitchControlItem].self, key: "stm32link.switches.v1") ?? SwitchControlItem.defaults
        self.sliders = Self.loadJSON([SliderControlItem].self, key: "stm32link.sliders.v1") ?? SliderControlItem.defaults
        self.macros = Self.loadJSON([MacroButtonItem].self, key: "stm32link.macros.v1") ?? MacroButtonItem.defaults
    }

    // MARK: - Connection Lifecycle

    func connect() {
        manuallyDisconnected = false
        reconnectTask?.cancel()
        disconnectInternal(keepState: true)

        let host = config.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, let url = URL(string: "ws://\(host):\(config.port)/ws") else {
            connectionState = .failed("Địa chỉ IP hoặc Port không hợp lệ")
            return
        }

        connectionState = .connecting
        appendTerminal(.sys, "Đang kết nối tới \(url.absoluteString)...")

        let sessionConfig = URLSessionConfiguration.default
        sessionConfig.timeoutIntervalForRequest = 8
        sessionConfig.waitsForConnectivity = false
        let session = URLSession(configuration: sessionConfig)
        self.urlSession = session

        let task = session.webSocketTask(with: url)
        self.webSocketTask = task
        task.resume()

        // Send initial ping / list_ports to verify socket handshake
        sendEnvelope(["type": "list_ports"])
        sendPing()
        startReceiveLoop(for: task)
        startPingTimer()
    }

    func disconnect() {
        manuallyDisconnected = true
        reconnectTask?.cancel()
        disconnectInternal(keepState: false)
        appendTerminal(.sys, "Đã ngắt kết nối.")
    }

    private func disconnectInternal(keepState: Bool) {
        pingTimer?.invalidate()
        pingTimer = nil
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        urlSession?.invalidateAndCancel()
        urlSession = nil
        serialConnected = false
        latencyMs = nil
        if !keepState {
            connectionState = .disconnected
        }
    }

    private func scheduleReconnectIfNeeded() {
        guard config.autoReconnect, !manuallyDisconnected else { return }
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self = self, !self.manuallyDisconnected, !self.connectionState.isConnected else { return }
                self.connect()
            }
        }
    }

    // MARK: - Sending Commands to Laptop / STM32

    func sendRawCommand(_ command: String, overrideLineEnding: LineEndingOption? = nil) {
        let trimmed = command.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return }

        guard connectionState.isConnected else {
            appendTerminal(.err, "Chưa kết nối tới Python Server trên Laptop.")
            return
        }

        let ending = overrideLineEnding ?? config.lineEnding
        sendEnvelope([
            "type": "send",
            "data": trimmed,
            "suffix": ending.suffix
        ])
        appendTerminal(.tx, trimmed)
    }

    func toggleSwitch(id: UUID) {
        guard let idx = switches.firstIndex(where: { $0.id == id }) else { return }
        switches[idx].isOn.toggle()
        let cmd = switches[idx].isOn ? switches[idx].onCommand : switches[idx].offCommand
        sendRawCommand(cmd)
    }

    func updateSlider(id: UUID, newValue: Double, forceSend: Bool = false) {
        guard let idx = sliders.firstIndex(where: { $0.id == id }) else { return }
        sliders[idx].value = newValue

        let now = Date()
        if !forceSend, let last = lastSliderSendTime[id], now.timeIntervalSince(last) < 0.06 {
            return
        }
        lastSliderSendTime[id] = now

        let intVal = Int(newValue.rounded())
        let cmd = "\(sliders[idx].commandPrefix)\(intVal)"
        sendRawCommand(cmd)
    }

    func sendEmergencyStop() {
        for idx in switches.indices {
            switches[idx].isOn = false
        }
        for idx in sliders.indices {
            sliders[idx].value = sliders[idx].minValue
        }
        sendRawCommand("STOP")
    }

    func requestPortList() {
        sendEnvelope(["type": "list_ports"])
    }

    func openSerialPort(port: String, baudrate: Int, mock: Bool) {
        sendEnvelope([
            "type": "serial_connect",
            "port": port,
            "baudrate": baudrate,
            "mock": mock
        ])
    }

    func closeSerialPort() {
        sendEnvelope(["type": "serial_disconnect"])
    }

    func clearTerminal() {
        terminalEntries.removeAll()
    }

    func clearTelemetry() {
        sensorOrder.removeAll()
        sensors.removeAll()
        selectedChartKey = nil
    }

    func resetControlsToDefaults() {
        switches = SwitchControlItem.defaults
        sliders = SliderControlItem.defaults
        macros = MacroButtonItem.defaults
    }

    // MARK: - Internal WebSocket Messaging

    private func sendEnvelope(_ payload: [String: Any]) {
        guard let task = webSocketTask,
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let jsonText = String(data: data, encoding: .utf8) else {
            return
        }
        task.send(.string(jsonText)) { [weak self] error in
            if let error = error {
                Task { @MainActor [weak self] in
                    self?.handleSocketError(error)
                }
            }
        }
    }

    private func startReceiveLoop(for task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self = self, self.webSocketTask === task else { return }
                switch result {
                case .success(let message):
                    if !self.connectionState.isConnected {
                        self.connectionState = .connected
                        self.appendTerminal(.sys, "Kết nối WebSocket thành công!")
                    }
                    switch message {
                    case .string(let text):
                        self.handleIncomingText(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handleIncomingText(text)
                        }
                    @unknown default:
                        break
                    }
                    self.startReceiveLoop(for: task)
                case .failure(let error):
                    self.handleSocketError(error)
                }
            }
        }
    }

    private func handleSocketError(_ error: Error) {
        guard !manuallyDisconnected else { return }
        let msg = error.localizedDescription
        disconnectInternal(keepState: true)
        connectionState = .failed(msg)
        appendTerminal(.err, "Mất kết nối: \(msg)")
        scheduleReconnectIfNeeded()
    }

    private func handleIncomingText(_ text: String) {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else {
            // Raw non-JSON fallback
            appendTerminal(.rx, text)
            ingestParsedValues(UARTParser.parseNumericValues(from: text))
            return
        }

        switch type {
        case "status":
            serialConnected = (json["serial_connected"] as? Bool) ?? false
            activeComPort = (json["port"] as? String) ?? ""
            activeBaudrate = (json["baudrate"] as? Int) ?? 115200
            isMockMode = (json["mock_mode"] as? Bool) ?? false
            if let ports = json["ports"] as? [String] {
                availablePorts = ports
            }
            if let msg = json["message"] as? String, !msg.isEmpty {
                appendTerminal(.sys, msg)
            }

        case "rx":
            let raw = (json["raw"] as? String) ?? ""
            if !raw.isEmpty {
                appendTerminal(.rx, raw)
            }
            var parsedValues: [String: Double] = [:]
            if let parsedDict = json["parsed"] as? [String: Any] {
                for (k, v) in parsedDict {
                    if let num = v as? NSNumber {
                        parsedValues[UARTParser.normalizeKey(k)] = num.doubleValue
                    }
                }
            }
            if parsedValues.isEmpty && !raw.isEmpty {
                parsedValues = UARTParser.parseNumericValues(from: raw)
            }
            ingestParsedValues(parsedValues)

        case "pong":
            if let sentTs = json["ts"] as? Double {
                let nowMs = Date().timeIntervalSince1970 * 1000.0
                let rtt = max(1, Int((nowMs - sentTs).rounded()))
                latencyMs = rtt
            }

        case "error":
            let message = (json["message"] as? String) ?? "Lỗi từ Server"
            appendTerminal(.err, message)

        default:
            break
        }
    }

    private func ingestParsedValues(_ values: [String: Double]) {
        guard !values.isEmpty else { return }
        let now = Date()

        for (key, value) in values {
            if var existing = sensors[key] {
                existing.latestValue = value
                existing.minValue = min(existing.minValue, value)
                existing.maxValue = max(existing.maxValue, value)
                existing.lastUpdated = now
                existing.history.append(SensorPoint(timestamp: now, value: value))
                if existing.history.count > maxHistoryPoints {
                    existing.history.removeFirst(existing.history.count - maxHistoryPoints)
                }
                sensors[key] = existing
            } else {
                let meta = UARTParser.metadata(for: key)
                let channel = SensorChannel(
                    id: key,
                    displayName: meta.name,
                    unit: meta.unit,
                    icon: meta.icon,
                    latestValue: value,
                    minValue: value,
                    maxValue: value,
                    history: [SensorPoint(timestamp: now, value: value)],
                    lastUpdated: now
                )
                sensors[key] = channel
                sensorOrder.append(key)
                if selectedChartKey == nil {
                    selectedChartKey = key
                }
            }
        }
    }

    private func appendTerminal(_ direction: TerminalDirection, _ text: String) {
        terminalEntries.append(TerminalEntry(timestamp: Date(), direction: direction, text: text))
        if terminalEntries.count > maxTerminalLines {
            terminalEntries.removeFirst(terminalEntries.count - maxTerminalLines)
        }
    }

    private func startPingTimer() {
        pingTimer?.invalidate()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sendPing()
            }
        }
    }

    private func sendPing() {
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        sendEnvelope(["type": "ping", "ts": nowMs])
    }

    // MARK: - Persistence Helpers

    private func saveConfig() {
        saveJSON(config, key: configKey)
    }

    private func saveJSON<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
