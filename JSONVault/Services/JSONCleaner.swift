// Strips log noise around JSON payloads (logcat, iOS, syslog, docker, log levels),
// extracts the JSON region and applies string-aware soft repairs. Never returns a
// silent fragment: truncated or broken JSON is reported as an error.

import Foundation

struct JSONCleaner {

    // MARK: - Public API

    static func clean(_ raw: String) -> CleanResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return noJSONFound(raw, transforms: []) }

        if let value = try? JSONParser.parse(trimmed) {
            return success(value, transforms: [])
        }

        var transforms: [String] = []
        var working = trimmed

        if let stripped = stripLogcat(working) {
            working = stripped
            transforms.append("stripped_logcat")
        } else {
            for (regex, label) in perLinePrefixes {
                if let stripped = stripPerLine(working, regex: regex) {
                    working = stripped
                    transforms.append(label)
                    break
                }
            }
        }

        if let stripped = stripLeadingLogLevel(working) {
            working = stripped
            transforms.append("stripped_log_level")
        }

        let result = extract(from: working, transforms: transforms)
        // Logs often print JSON already escaped: {\"a\":\"b\"}
        if !result.ok, working.contains("\\\"") {
            let unescaped = working.replacingOccurrences(of: "\\\"", with: "\"")
            let retry = extract(from: unescaped, transforms: transforms + ["unescaped_json"])
            if retry.ok { return retry }
        }
        return result
    }

    // MARK: - Results

    private static func success(_ value: JSONValue, transforms: [String]) -> CleanResult {
        var value = value
        var transforms = transforms
        // A JSON string that itself contains JSON (stringified payload) → unwrap it.
        if case .string(let inner) = value,
           let first = inner.trimmingCharacters(in: .whitespacesAndNewlines).first,
           first == "{" || first == "[",
           let unwrapped = try? JSONParser.parse(inner) {
            value = unwrapped
            transforms.append("unwrapped_string")
        }
        return CleanResult(ok: true, cleaned: JSONFormatter.format(value), value: value,
                           transforms: transforms, error: nil)
    }

    private static func noJSONFound(_ raw: String, transforms: [String]) -> CleanResult {
        CleanResult(
            ok: false, cleaned: raw, value: nil, transforms: transforms,
            error: String(localized: "No JSON object or array found",
                          comment: "Cleaner error: input contains no JSON")
        )
    }

    // MARK: - Extraction

    private struct ValidRegion {
        let range: Range<Int>
        let value: JSONValue
        let repairs: [String]
    }

    private struct BrokenRegion {
        let range: Range<Int>
        let error: String
    }

    private static func extract(from text: String, transforms: [String]) -> CleanResult {
        let bytes = Array(text.utf8)
        var valid: [ValidRegion] = []
        var broken: [BrokenRegion] = []
        scanRegions(bytes, in: 0..<bytes.count, valid: &valid, broken: &broken)

        let largestBroken = broken.max { $0.range.count < $1.range.count }
        guard let best = valid.max(by: { $0.range.count < $1.range.count }) else {
            guard let largestBroken else { return noJSONFound(text, transforms: transforms) }
            return failure(bytes, largestBroken, transforms: transforms)
        }
        // A larger broken/truncated JSON wins over a smaller valid piece: never return a fragment.
        if let largestBroken, largestBroken.range.count > best.range.count {
            return failure(bytes, largestBroken, transforms: transforms)
        }

        var applied = transforms
        if best.range.count != bytes.count { applied.append("extracted_json") }
        applied.append(contentsOf: best.repairs)
        return success(best.value, transforms: applied)
    }

    private static func failure(_ bytes: [UInt8], _ region: BrokenRegion, transforms: [String]) -> CleanResult {
        CleanResult(ok: false, cleaned: String(decoding: bytes[region.range], as: UTF8.self),
                    value: nil, transforms: transforms, error: region.error)
    }

    /// Finds bracketed regions in `range`, parsing each. Regions that are not JSON-like
    /// (e.g. "[403 Forbidden: {...}]") are searched recursively for inner JSON.
    private static func scanRegions(
        _ bytes: [UInt8],
        in range: Range<Int>,
        valid: inout [ValidRegion],
        broken: inout [BrokenRegion]
    ) {
        var i = range.lowerBound
        while i < range.upperBound {
            let c = bytes[i]
            guard c == UInt8(ascii: "{") || c == UInt8(ascii: "[") else { i += 1; continue }

            let jsonLike = looksLikeJSON(bytes, openAt: i, limit: range.upperBound)
            switch regionEnd(bytes, start: i, limit: range.upperBound) {
            case .balanced(let end):
                let region = i..<(end + 1)
                switch attemptParse(String(decoding: bytes[region], as: UTF8.self)) {
                case .success(let parsed):
                    valid.append(ValidRegion(range: region, value: parsed.value, repairs: parsed.repairs))
                case .failure(let error):
                    let validBefore = valid.count
                    if !jsonLike {
                        scanRegions(bytes, in: (i + 1)..<end, valid: &valid, broken: &broken)
                    }
                    if valid.count == validBefore {
                        broken.append(BrokenRegion(range: region, error: error.localizedDescription))
                    }
                }
                i = end + 1
            case .mismatched(let at):
                if jsonLike {
                    let region = i..<(at + 1)
                    broken.append(BrokenRegion(range: region, error: parseError(bytes, region)))
                    i = at + 1
                } else {
                    i += 1
                }
            case .unterminated:
                if jsonLike {
                    let region = i..<range.upperBound
                    broken.append(BrokenRegion(range: region, error: parseError(bytes, region)))
                    i = range.upperBound
                } else {
                    i += 1
                }
            }
        }
    }

    private static func parseError(_ bytes: [UInt8], _ region: Range<Int>) -> String {
        let text = String(decoding: bytes[region], as: UTF8.self)
        if case .failure(let error) = attemptParse(text) { return error.localizedDescription }
        return String(localized: "Invalid JSON", comment: "Cleaner generic error")
    }

    private enum RegionEnd {
        case balanced(Int)
        case mismatched(Int)
        case unterminated
    }

    /// Bracket matching that respects JSON strings and escapes.
    private static func regionEnd(_ bytes: [UInt8], start: Int, limit: Int) -> RegionEnd {
        var stack: [UInt8] = []
        var inString = false
        var escaped = false
        var j = start
        while j < limit {
            let c = bytes[j]
            if inString {
                if escaped { escaped = false }
                else if c == UInt8(ascii: "\\") { escaped = true }
                else if c == UInt8(ascii: "\"") { inString = false }
            } else {
                switch c {
                case UInt8(ascii: "\""):
                    inString = true
                case UInt8(ascii: "{"), UInt8(ascii: "["):
                    stack.append(c)
                case UInt8(ascii: "}"), UInt8(ascii: "]"):
                    let opener = c == UInt8(ascii: "}") ? UInt8(ascii: "{") : UInt8(ascii: "[")
                    guard stack.last == opener else { return .mismatched(j) }
                    stack.removeLast()
                    if stack.isEmpty { return .balanced(j) }
                default:
                    break
                }
            }
            j += 1
        }
        return .unterminated
    }

    /// Whether the first token after the bracket is what real JSON would have there.
    private static func looksLikeJSON(_ bytes: [UInt8], openAt start: Int, limit: Int) -> Bool {
        var j = start + 1
        while j < limit, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[j]) { j += 1 }
        guard j < limit else { return false }
        let next = bytes[j]
        let smartQuoteLead: UInt8 = 0xE2 // first byte of “ / ”
        if bytes[start] == UInt8(ascii: "{") {
            return next == UInt8(ascii: "\"") || next == UInt8(ascii: "}") || next == smartQuoteLead
        }
        return [UInt8(ascii: "{"), UInt8(ascii: "["), UInt8(ascii: "\""), UInt8(ascii: "]"), smartQuoteLead]
            .contains(next)
    }

    // MARK: - Parse with soft repair

    private struct Parsed {
        let value: JSONValue
        let repairs: [String]
    }

    private static func attemptParse(_ text: String) -> Result<Parsed, JSONParseError> {
        let strictError: JSONParseError
        do {
            return .success(Parsed(value: try JSONParser.parse(text), repairs: []))
        } catch let error as JSONParseError {
            strictError = error
        } catch {
            return .failure(JSONParseError(message: error.localizedDescription, offset: 0, line: 1, column: 1))
        }

        let (repaired, labels) = softRepair(text)
        guard !labels.isEmpty, let value = try? JSONParser.parse(repaired) else {
            return .failure(strictError)
        }
        return .success(Parsed(value: value, repairs: labels))
    }

    /// String-aware repair: smart double quotes used as delimiters → straight quotes,
    /// trailing commas before } or ] removed. Content inside valid strings is never touched.
    private static func softRepair(_ text: String) -> (String, [String]) {
        let scalars = Array(text.unicodeScalars)
        var result = String.UnicodeScalarView()
        var inString = false
        var smartString = false
        var escaped = false
        var fixedQuotes = false
        var fixedCommas = false

        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            defer { i += 1 }
            if inString {
                if escaped {
                    escaped = false
                    result.append(s)
                } else if s == "\\" {
                    escaped = true
                    result.append(s)
                } else if s == "\"" || (smartString && (s == "\u{201C}" || s == "\u{201D}")) {
                    inString = false
                    if s != "\"" { fixedQuotes = true }
                    result.append("\"")
                } else {
                    result.append(s)
                }
                continue
            }
            switch s {
            case "\"":
                inString = true
                smartString = false
                result.append(s)
            case "\u{201C}", "\u{201D}":
                inString = true
                smartString = true
                fixedQuotes = true
                result.append("\"")
            case ",":
                var j = i + 1
                while j < scalars.count, scalars[j].properties.isWhitespace { j += 1 }
                if j < scalars.count, scalars[j] == "}" || scalars[j] == "]" {
                    fixedCommas = true
                } else {
                    result.append(s)
                }
            default:
                result.append(s)
            }
        }

        var labels: [String] = []
        if fixedQuotes { labels.append("fixed_smart_quotes") }
        if fixedCommas { labels.append("removed_trailing_commas") }
        return (String(result), labels)
    }

    // MARK: - Logcat

    // Android Studio: "2026-05-26 10:22:56.521  4020-4073  tag  package  I  message"
    // adb threadtime: "05-26 10:22:56.521  4020  4073 I tag: message"
    private static let logcatPatterns: [NSRegularExpression] = [
        #"^\s*\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\.\d+\s+(\d+-\d+)\s+(\S+)\s+\S+\s+[VDIWEFA]\s+"#,
        #"^\s*(?:\d{4}-)?\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\.\d+\s+(\d+\s+\d+)\s+[VDIWEFA]\s+([^:]*?)\s*:\s?"#,
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    private struct LogcatLine {
        let source: String?
        let message: String
    }

    /// Reassembles chunked logcat messages. Only lines from the same process/thread/tag as the
    /// line where the JSON starts are kept, so interleaved logs never leak into the payload.
    private static func stripLogcat(_ text: String) -> String? {
        var lines: [LogcatLine] = []
        var currentSource: String?
        var foundAny = false

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
            if let (source, message) = matchLogcat(line) {
                currentSource = source
                foundAny = true
                lines.append(LogcatLine(source: source, message: message))
            } else {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    lines.append(LogcatLine(source: currentSource, message: trimmed))
                }
            }
        }
        guard foundAny else { return nil }

        guard let start = lines.firstIndex(where: { $0.message.contains("{") || $0.message.contains("[") })
        else { return lines.map(\.message).joined() }

        let tail = lines[start...]
        let target = tail.first { $0.source != nil }?.source
        return tail
            .filter { $0.source == nil || $0.source == target }
            .map(\.message)
            .joined()
    }

    private static func matchLogcat(_ line: String) -> (String, String)? {
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        for regex in logcatPatterns {
            guard let match = regex.firstMatch(in: line, range: range) else { continue }
            let ids = ns.substring(with: match.range(at: 1))
                .components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: "-")
            let tag = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            return ("\(ids)|\(tag)", ns.substring(from: match.range.upperBound))
        }
        return nil
    }

    // MARK: - Other log prefixes

    private static let perLinePrefixes: [(NSRegularExpression, String)] = [
        (#"^\s*\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}(?:\.\d+)?\s+\S+\[\d+:\d+\]\s+"#, "stripped_ios_console"),
        (#"^\s*[A-Za-z]{3}\s+\d+\s+\d{2}:\d{2}:\d{2}\s+\S+\s+\S+\[\d+\]:\s+"#, "stripped_syslog"),
        (#"^\s*\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})?\s+"#, "stripped_docker"),
    ].compactMap { pattern, label in
        (try? NSRegularExpression(pattern: pattern)).map { ($0, label) }
    }

    private static let leadingLevel = try? NSRegularExpression(
        pattern: #"^\s*(?:\[?(?:VERBOSE|DEBUG|INFO|WARN(?:ING)?|ERROR|FATAL|TRACE|[VDIWEF])\]?[:/\s]+)+"#
    )

    private static func stripPerLine(_ text: String, regex: NSRegularExpression) -> String? {
        var found = false
        let lines = text.components(separatedBy: "\n").map { line -> String in
            let ns = line as NSString
            guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length))
            else { return line }
            found = true
            return ns.substring(from: match.range.upperBound)
        }
        return found ? lines.joined(separator: "\n") : nil
    }

    private static func stripLeadingLogLevel(_ text: String) -> String? {
        guard let leadingLevel else { return nil }
        let ns = text as NSString
        guard let match = leadingLevel.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.range.length > 0
        else { return nil }
        return ns.substring(from: match.range.upperBound)
    }
}
