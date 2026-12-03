// Serialises JSONValue back to text, preserving key order and number literals (no "\/" escaping).

import Foundation

enum JSONFormatter {

    static func format(_ value: JSONValue, pretty: Bool = true) -> String {
        var out = ""
        write(value, into: &out, level: 0, pretty: pretty)
        return out
    }

    /// JSON string literal for `s`, including the surrounding quotes.
    static func quote(_ s: String) -> String {
        var out = ""
        appendQuoted(s, into: &out)
        return out
    }

    // MARK: - Private

    private static let indentUnit = "  "

    private static func write(_ value: JSONValue, into out: inout String, level: Int, pretty: Bool) {
        switch value {
        case .null:            out += "null"
        case .bool(let b):     out += b ? "true" : "false"
        case .number(let n):   out += n
        case .string(let s):   appendQuoted(s, into: &out)
        case .array(let items):
            guard !items.isEmpty else { out += "[]"; return }
            out += "["
            for (i, item) in items.enumerated() {
                if i > 0 { out += "," }
                newline(into: &out, level: level + 1, pretty: pretty)
                write(item, into: &out, level: level + 1, pretty: pretty)
            }
            newline(into: &out, level: level, pretty: pretty)
            out += "]"
        case .object(let members):
            guard !members.isEmpty else { out += "{}"; return }
            out += "{"
            for (i, member) in members.enumerated() {
                if i > 0 { out += "," }
                newline(into: &out, level: level + 1, pretty: pretty)
                appendQuoted(member.key, into: &out)
                out += pretty ? ": " : ":"
                write(member.value, into: &out, level: level + 1, pretty: pretty)
            }
            newline(into: &out, level: level, pretty: pretty)
            out += "}"
        }
    }

    private static func newline(into out: inout String, level: Int, pretty: Bool) {
        guard pretty else { return }
        out += "\n"
        for _ in 0..<level { out += indentUnit }
    }

    private static func appendQuoted(_ s: String, into out: inout String) {
        out += "\""
        let needsEscaping = s.utf8.contains { $0 < 0x20 || $0 == 0x22 || $0 == 0x5C }
        guard needsEscaping else {
            out += s
            out += "\""
            return
        }
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"":     out += "\\\""
            case "\\":     out += "\\\\"
            case "\n":     out += "\\n"
            case "\r":     out += "\\r"
            case "\t":     out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
    }
}
