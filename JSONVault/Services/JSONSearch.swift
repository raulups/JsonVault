// Case-insensitive search over a JSON tree (keys and scalar values) or its raw text.

import Foundation

enum JSONSearch {

    static let maxResults = 10_000

    /// JSONPaths of matching nodes, in document order.
    static func paths(in value: JSONValue, query: String) -> [String] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        var results: [String] = []
        visit(value, key: nil, path: JSONPath.root, needle: needle, into: &results)
        return results
    }

    /// Ranges of every occurrence of `query` in `text`.
    static func ranges(in text: String, query: String) -> [NSRange] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        let ns = text as NSString
        var results: [NSRange] = []
        var searchRange = NSRange(location: 0, length: ns.length)
        while results.count < maxResults {
            let found = ns.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange)
            guard found.location != NSNotFound else { break }
            results.append(found)
            let next = found.location + max(found.length, 1)
            searchRange = NSRange(location: next, length: ns.length - next)
        }
        return results
    }

    // MARK: - Private

    private static func visit(
        _ value: JSONValue, key: String?, path: String, needle: String, into results: inout [String]
    ) {
        guard results.count < maxResults else { return }
        if (key.map { contains($0, needle) } ?? false) || scalarMatches(value, needle) {
            results.append(path)
        }
        switch value {
        case .object(let members):
            for member in members {
                visit(member.value, key: member.key, path: JSONPath.child(path, key: member.key),
                      needle: needle, into: &results)
            }
        case .array(let items):
            for (i, item) in items.enumerated() {
                visit(item, key: nil, path: JSONPath.child(path, index: i), needle: needle, into: &results)
            }
        default:
            break
        }
    }

    private static func scalarMatches(_ value: JSONValue, _ needle: String) -> Bool {
        switch value {
        case .string(let s): return contains(s, needle)
        case .number(let n): return contains(n, needle)
        case .bool(let b):   return contains(b ? "true" : "false", needle)
        case .null:          return contains("null", needle)
        case .array, .object: return false
        }
    }

    private static func contains(_ haystack: String, _ needle: String) -> Bool {
        haystack.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}
