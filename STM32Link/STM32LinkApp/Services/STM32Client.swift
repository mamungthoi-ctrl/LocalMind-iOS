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

    // Board sac PV (B-G474E-DPOW1): dong trang thai moi nhat, cua so 3 phut, su kien
    @Published var pv: PVStatus? = nil
    @Published var pvHistory: [PVStatus] = []
    @Published var pvEvents: [PVEvent] = []

    private var webSocketTask: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private var pingTimer: Timer?
    private var reconnectTask: Task<Void, Never>?
    private var manuallyDisconnected = false

    private let configKey = "stm32link.config.v1"

    private let maxHistoryPoints = 100
    private let maxTerminalLines = 400
    private let pvWindow: TimeInterval = 180     // 3 phut, giong HMI CubeMonitor
    private let maxEvents = 100

    init() {
        self.config = Self.loadJSON(ServerConnectionConfig.self, key: "stm32link.config.v1") ?? .default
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
        pvHistory.removeAll()
    }

    func clearEvents() {
        pvEvents.removeAll()
    }

    /// Du lieu board sac cu hon 3,5 s (firmware gui 1 dong/giay) -> coi nhu mat du lieu.
    func pvIsStale(at now: Date = Date()) -> Bool {
        guard let last = pv?.timestamp else { return true }
        return now.timeIntervalSince(last) > 3.5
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
            if let status = PVStatus.parse(text) {
                ingestPV(status)
            } else {
                ingestParsedValues(UARTParser.parseNumericValues(from: text))
            }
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
            // Dong trang thai board sac PV: tu doc (SAFE dang hex, chu giai doan sac), bo qua ban parse chung cua server
            if let status = PVStatus.parse(raw) {
                ingestPV(status)
                break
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

    private func ingestPV(_ s: PVStatus) {
        if let old = pv {
            if old.stage != s.stage {
                addEvent(.info, "Giai đoạn sạc: \(old.stage.rawValue) → \(s.stage.rawValue)")
            }
            for flag in SafeFlag.all where (s.safe & flag.bit) != (old.safe & flag.bit) {
                let on = (s.safe & flag.bit) != 0
                let level: PVEventLevel = on ? (flag.bit == 0x08 ? .warning : .alarm) : .info
                addEvent(level, (on ? "Bảo vệ: " : "Hết lỗi: ") + flag.text)
            }
            let outs: [(Bool, Bool, String, PVEventLevel)] = [
                (old.alarm, s.alarm, "Relay PA4 ALARM", .alarm),
                (old.batLow, s.batLow, "Relay PA5 BAT_LOW (PLC I0.0)", .warning),
                (old.batFull, s.batFull, "Relay PA6 BAT_FULL (PLC I0.1)", .info),
                (old.pvOK, s.pvOK, "Relay PC0 PV_OK (PLC I0.2)", .info)
            ]
            for (was, now, name, level) in outs where was != now {
                addEvent(now ? level : .info, "\(name) \(now ? "BẬT" : "TẮT")")
            }
            let ins: [(Bool, Bool, String)] = [(old.sw1, s.sw1, "SW1 (PC1)"), (old.na1, s.na1, "NA1 (PF1)"), (old.vr, s.vr, "VR5k (PC9)")]
            for (was, now, name) in ins where was != now {
                addEvent(.info, "Kích tay \(name) = \(now ? 1 : 0)")
            }
        } else {
            addEvent(.info, "Bắt đầu nhận dữ liệu từ board sạc PV")
        }

        pv = s
        pvHistory.append(s)
        let cutoff = s.timestamp.addingTimeInterval(-pvWindow)
        if let firstKeep = pvHistory.firstIndex(where: { $0.timestamp >= cutoff }), firstKeep > 0 {
            pvHistory.removeFirst(firstKeep)
        }
    }

    private func addEvent(_ level: PVEventLevel, _ text: String) {
        pvEvents.insert(PVEvent(time: Date(), level: level, text: text), at: 0)
        if pvEvents.count > maxEvents {
            pvEvents.removeLast(pvEvents.count - maxEvents)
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
