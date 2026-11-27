import Foundation

/// Flexibly extracts numeric telemetry pairs from raw STM32 UART lines.
/// Supports JSON (`{"temp":28.5,"hum":64}`), Key=Value (`TEMP=28.5, HUM=64`),
/// Key:Value (`T:28.5 V:3.31`), and gracefully ignores pure text logs.
enum UARTParser {
    static func parseNumericValues(from rawLine: String) -> [String: Double] {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }

        // 1. Try JSON object first
        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var result: [String: Double] = [:]
            for (key, value) in obj {
                if let num = value as? NSNumber {
                    // Distinguish booleans cleanly (0 or 1 still useful, or numeric float/int)
                    result[normalizeKey(key)] = num.doubleValue
                } else if let str = value as? String, let parsed = Double(str) {
                    result[normalizeKey(key)] = parsed
                }
            }
            if !result.isEmpty {
                return result
            }
        }

        // 2. Fallback: Regex for KEY=12.34 or KEY:12.34
        let pattern = #"([A-Za-z][A-Za-z0-9_]{0,19})\s*[:=]\s*([-+]?\d+(?:\.\d+)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
        let nsString = trimmed as NSString
        let matches = regex.matches(in: trimmed, range: NSRange(location: 0, length: nsString.length))

        var result: [String: Double] = [:]
        for match in matches where match.numberOfRanges == 3 {
            let key = nsString.substring(with: match.range(at: 1))
            let valStr = nsString.substring(with: match.range(at: 2))
            if let val = Double(valStr) {
                result[normalizeKey(key)] = val
            }
        }
        return result
    }

    static func normalizeKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    static func metadata(for key: String) -> (name: String, unit: String, icon: String) {
        let k = key.uppercased()
        if k.contains("TEMP") || k == "T" {
            return ("Nhiệt độ", "°C", "thermometer.medium")
        }
        if k.contains("HUM") || k == "RH" || k == "H" {
            return ("Độ ẩm", "%", "humidity.fill")
        }
        if k.contains("VOLT") || k == "V" || k.contains("BAT") || k == "VCC" {
            return ("Điện áp", "V", "bolt.fill")
        }
        if k.contains("CURR") || k == "AMP" || k == "I" || k == "MA" {
            return ("Dòng điện", k == "MA" ? "mA" : "A", "waveform.path.ecg")
        }
        if k.contains("RPM") || k.contains("SPEED") {
            return ("Tốc độ", "RPM", "gauge.with.needle.fill")
        }
        if k.contains("PWM") || k.contains("DUTY") {
            return ("PWM", "%", "slider.horizontal.3")
        }
        if k.contains("DIST") || k.contains("SONAR") {
            return ("Khoảng cách", "cm", "ruler.fill")
        }
        if k.contains("PRESS") || k == "PA" {
            return ("Áp suất", "hPa", "barometer")
        }
        if k.contains("LIGHT") || k.contains("LUX") {
            return ("Ánh sáng", "lux", "sun.max.fill")
        }
        if k.contains("ADC") {
            return (k, "raw", "cpu")
        }
        return (k, "", "waveform")
    }
}
