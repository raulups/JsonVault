

import Foundation

struct JSONCleaner {

    // MARK: - Public API

    static func clean(_ raw: String) -> CleanResult {
        
        if let direct = tryParseDirect(raw) {
            return direct
        }

        var transforms: [String] = []
        var working = raw

        
        let (logcatResult, wasLogcat) = stripLogcat(working)
        if wasLogcat {
            working = logcatResult
            transforms.append("stripped_logcat")
        }

        if !wasLogcat {
            let candidates: [(pattern: String, label: String)] = [
                (#"^\s*\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}(?:\.\d+)?\s+\S+\[\d+:\d+\]\s+"#,
                 "stripped_ios_console"),
                (#"^\s*[A-Za-z]{3}\s+\d+\s+\d{2}:\d{2}:\d{2}\s+\S+\s+\S+\[\d+\]:\s+"#,
                 "stripped_syslog"),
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

        let levelPattern =
            #"^\s*(?:\[?(?:VERBOSE|DEBUG|INFO|WARN(?:ING)?|ERROR|FATAL|TRACE|[VDIWEF])\]?[:/\s]+)+"#
        let (levelResult, hadLevel) = stripLeadingPattern(working, nsPattern: levelPattern)
        if hadLevel {
            working = levelResult
            transforms.append("stripped_log_level")
        }

        
        let (repaired, repairLabels) = softRepair(working)
        working = repaired

        
        guard let extracted = findBestJSONSubstring(in: working) else {
            return CleanResult(
                ok: false,
                cleaned: raw,
                value: nil,
                transforms: transforms + repairLabels,
                error: String(
                    localized: "No JSON object or array found",
                    comment: "Cleaner error: input contains no JSON"
                )
            )
        }
        let normalizedWorking = working.trimmingCharacters(in: .whitespacesAndNewlines)
        if extracted != normalizedWorking {
            transforms.append("extracted_json")
        }
        transforms.append(contentsOf: repairLabels)
        working = extracted

        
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

    // MARK: - Direct parse

    
    private static func tryParseDirect(_ raw: String) -> CleanResult? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !hasObviousCorruption(trimmed) else { return nil }
        guard let data = trimmed.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else { return nil }

        if let prettyData = try? JSONSerialization.data(withJSONObject: parsed, options: [.prettyPrinted]),
           let pretty = String(data: prettyData, encoding: .utf8) {
            return CleanResult(ok: true, cleaned: pretty, value: parsed, transforms: [], error: nil)
        }
        return CleanResult(ok: true, cleaned: trimmed, value: parsed, transforms: [], error: nil)
    }

    
    private static func hasObviousCorruption(_ s: String) -> Bool {
        if s.contains("\u{201C}") || s.contains("\u{201D}") ||
           s.contains("\u{2018}") || s.contains("\u{2019}") { return true }
        if let rx = try? NSRegularExpression(pattern: #",\s*[\}\]]"#) {
            let range = NSRange(s.startIndex..., in: s)
            if rx.firstMatch(in: s, range: range) != nil { return true }
        }
        return false
    }

    // MARK: - Logcat stripping (kept for split-key reassembly)

    private static func stripLogcat(_ text: String) -> (String, Bool) {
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
        
        return (fragments.joined(), true)
    }

    // MARK: - Per-line / leading pattern stripping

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

    // MARK: - Universal JSON extraction

    
    private static func findBestJSONSubstring(in text: String) -> String? {
        let chars = Array(text)
        var best: String?
        var bestLength = 0
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "{" || c == "[" {
                if let candidate = extractBalanced(chars: chars, startingAt: i),
                   isValidJSON(candidate) {
                    if candidate.count > bestLength {
                        best = candidate
                        bestLength = candidate.count
                    }
                    
                    
                }
            }
            i += 1
        }
        return best
    }

    
    private static func extractBalanced(chars: [Character], startingAt start: Int) -> String? {
        let openChar = chars[start]
        let closeChar: Character = (openChar == "{") ? "}" : "]"

        var depth = 0
        var inString = false
        var escapeNext = false

        for i in start..<chars.count {
            let c = chars[i]
            if escapeNext           { escapeNext = false; continue }
            if c == "\\" && inString { escapeNext = true; continue }
            if c == "\""            { inString.toggle(); continue }
            if inString             { continue }

            if c == openChar        { depth += 1 }
            else if c == closeChar  {
                depth -= 1
                if depth == 0 { return String(chars[start ... i]) }
            }
        }
        return nil
    }

    private static func isValidJSON(_ s: String) -> Bool {
        guard let data = s.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
    }

    // MARK: - Soft repair

    private static func softRepair(_ text: String) -> (String, [String]) {
        var result = text
        var labels: [String] = []

        let pairs: [(String, String)] = [
            ("\u{201C}", "\""), ("\u{201D}", "\""),
            ("\u{2018}", "'"),  ("\u{2019}", "'"),
        ]
        var fixedQuotes = false
        for (smart, straight) in pairs {
            if result.contains(smart) {
                result = result.replacingOccurrences(of: smart, with: straight)
                fixedQuotes = true
            }
        }
        if fixedQuotes { labels.append("fixed_smart_quotes") }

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
