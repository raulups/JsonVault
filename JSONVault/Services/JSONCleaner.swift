// JSONCleaner — strips log noise and repairs raw JSON payloads
import Foundation

struct JSONCleaner {

    // MARK: - Public API

    /// Clean `raw` text, stripping log prefixes and repairing common issues.
    /// Returns a `CleanResult` describing what was done.
    static func clean(_ raw: String) -> CleanResult {
        var transforms: [String] = []
        var working = raw

        // 1. Android logcat (handles split-key reassembly across chunked lines)
        let (logcatResult, wasLogcat) = stripLogcat(working)
        if wasLogcat {
            working = logcatResult
            transforms.append("stripped_logcat")
        }

        // 2. iOS Console / syslog / Docker per-line patterns (only when not logcat)
        if !wasLogcat {
            let candidates: [(pattern: String, label: String)] = [
                // iOS Console: "2026-05-26 10:22:56.521 AppName[1234:5678] "
                (#"^\s*\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}(?:\.\d+)?\s+\S+\[\d+:\d+\]\s+"#,
                 "stripped_ios_console"),
                // syslog: "May 26 10:22:56 host app[pid]: "
                (#"^\s*[A-Za-z]{3}\s+\d+\s+\d{2}:\d{2}:\d{2}\s+\S+\s+\S+\[\d+\]:\s+"#,
                 "stripped_syslog"),
                // Docker / journalctl ISO: "2026-05-26T10:22:56.521Z "
                (#"^\s*\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})?\s+"#,
                 "stripped_docker"),
            ]
            for (pattern, label) in candidates {
                let (result, found) = stripPerLine(working, nsPattern: pattern)
                if found {
                    working = result
                    transforms.append(label)
                    break
                }
            }
        }

        // 3. Leading log-level tokens: "[INFO]", "DEBUG:", "W/Tag:", etc.
        let levelPattern =
            #"^\s*(?:\[?(?:VERBOSE|DEBUG|INFO|WARN(?:ING)?|ERROR|FATAL|TRACE|[VDIWEF])\]?[:/\s]+)+"#
        let (levelResult, hadLevel) = stripLeadingPattern(working, nsPattern: levelPattern)
        if hadLevel {
            working = levelResult
            transforms.append("stripped_log_level")
        }

        // 4. Extract the JSON substring (first { or [ … matching } or ])
        guard let extracted = extractJSONSubstring(from: working) else {
            return CleanResult(
                ok: false,
                cleaned: raw,
                value: nil,
                transforms: transforms,
                error: String(
                    localized: "No JSON object or array found",
                    comment: "Cleaner error: input contains no JSON"
                )
            )
        }
        if extracted != working.trimmingCharacters(in: .whitespacesAndNewlines) {
            transforms.append("extracted_json")
        }
        working = extracted

        // 5. Soft repair: smart quotes → straight, remove trailing commas
        let (repaired, repairLabels) = softRepair(working)
        working = repaired
        transforms.append(contentsOf: repairLabels)

        // 6. Parse
        guard let data = working.data(using: .utf8) else {
            return CleanResult(
                ok: false, cleaned: working, value: nil, transforms: transforms,
                error: String(
                    localized: "String encoding failed",
                    comment: "Cleaner error: UTF-8 encoding failed"
                )
            )
        }

        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            return CleanResult(
                ok: false, cleaned: working, value: nil, transforms: transforms,
                error: error.localizedDescription
            )
        }

        // 7. Pretty-print
        guard
            let prettyData = try? JSONSerialization.data(
                withJSONObject: parsed, options: [.prettyPrinted]
            ),
            let pretty = String(data: prettyData, encoding: .utf8)
        else {
            return CleanResult(ok: true, cleaned: working, value: parsed,
                               transforms: transforms, error: nil)
        }

        return CleanResult(ok: true, cleaned: pretty, value: parsed,
                           transforms: transforms, error: nil)
    }

    // MARK: - Logcat stripping

    /// Strip Android logcat prefixes line by line, then concatenate the bare fragments.
    ///
    /// This handles the okhttp chunking case where a JSON key is split across two log lines:
    ///
    ///     {"a":"foo","b":{"cod
    ///     2026-05-26 10:22:56.521  4020-4073  okhttp.OkHttpClient  com.example.app  I  e":"BAR"}}
    ///
    /// The PID-TID token is `\d+-\d+` (one hyphenated token).
    /// Fragments are joined without a separator so split keys reassemble correctly.
    private static func stripLogcat(_ text: String) -> (String, Bool) {
        // DATE TIME  PID-TID  TAG  PACKAGE  LEVEL  (trailing spaces)
        let pattern =
            #"^\s*\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\.\d+\s+\d+-\d+\s+\S+\s+\S+\s+[VDIWEF]\s+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return (text, false)
        }

        let lines = text.components(separatedBy: "\n")
        var fragments: [String] = []
        var foundAny = false

        for line in lines {
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let match = regex.firstMatch(in: line, range: range) {
                // Keep only the JSON fragment after the logcat prefix
                fragments.append(ns.substring(from: match.range.upperBound))
                foundAny = true
            } else {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    fragments.append(trimmed)
                }
            }
        }

        guard foundAny else { return (text, false) }
        // Join without separator: okhttp can split a key mid-byte-sequence
        return (fragments.joined(), true)
    }

    // MARK: - Per-line pattern stripping

    private static func stripPerLine(_ text: String, nsPattern: String) -> (String, Bool) {
        guard let regex = try? NSRegularExpression(
            pattern: nsPattern, options: [.anchorsMatchLines]
        ) else { return (text, false) }

        let lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var found = false

        for line in lines {
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let match = regex.firstMatch(in: line, range: range) {
                result.append(ns.substring(from: match.range.upperBound))
                found = true
            } else {
                result.append(line)
            }
        }

        return (result.joined(separator: "\n"), found)
    }

    private static func stripLeadingPattern(_ text: String, nsPattern: String) -> (String, Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let regex = try? NSRegularExpression(pattern: nsPattern) else {
            return (text, false)
        }
        let ns = trimmed as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: trimmed, range: range) else {
            return (text, false)
        }
        return (ns.substring(from: match.range.upperBound), true)
    }

    // MARK: - JSON extraction

    /// Find the substring spanning from the first `{` or `[` to its matching closing bracket.
    private static func extractJSONSubstring(from text: String) -> String? {
        let chars = Array(text)

        var startIndex: Int?
        var openChar: Character = "{"
        var closeChar: Character = "}"

        for (i, c) in chars.enumerated() {
            if c == "{" || c == "[" {
                startIndex = i
                openChar = c
                closeChar = (c == "{") ? "}" : "]"
                break
            }
        }

        guard let start = startIndex else { return nil }

        var depth = 0
        var inString = false
        var escapeNext = false
        var endIndex: Int?

        for i in start ..< chars.count {
            let c = chars[i]
            if escapeNext          { escapeNext = false; continue }
            if c == "\\" && inString { escapeNext = true; continue }
            if c == "\""           { inString.toggle(); continue }
            if inString            { continue }

            if      c == openChar  { depth += 1 }
            else if c == closeChar {
                depth -= 1
                if depth == 0 { endIndex = i; break }
            }
        }

        guard let end = endIndex else { return nil }
        return String(chars[start ... end])
    }

    // MARK: - Soft repair

    private static func softRepair(_ text: String) -> (String, [String]) {
        var result = text
        var labels: [String] = []

        // Smart quotes → ASCII quotes
        let pairs: [(String, String)] = [
            ("\u{201C}", "\""), ("\u{201D}", "\""),  // " "
            ("\u{2018}", "'"),  ("\u{2019}", "'"),   // ' '
        ]
        var fixedQuotes = false
        for (smart, straight) in pairs {
            if result.contains(smart) {
                result = result.replacingOccurrences(of: smart, with: straight)
                fixedQuotes = true
            }
        }
        if fixedQuotes { labels.append("fixed_smart_quotes") }

        // Trailing commas before } or ]
        if let rx = try? NSRegularExpression(pattern: #",\s*([\}\]])"#) {
            let ns = NSRange(result.startIndex..., in: result)
            let replaced = rx.stringByReplacingMatches(in: result, range: ns, withTemplate: "$1")
            if replaced != result {
                result = replaced
                labels.append("removed_trailing_commas")
            }
        }

        return (result, labels)
    }
}
