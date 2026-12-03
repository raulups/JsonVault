// Order-preserving JSON value model. Numbers keep their original literal so nothing is reformatted.

import Foundation

indirect enum JSONValue: Hashable, Sendable {
    case null
    case bool(Bool)
    /// Original number literal (e.g. "1.0", "1e10", "12345678901234567890").
    case number(String)
    case string(String)
    case array([JSONValue])
    case object([JSONMember])

    var isContainer: Bool {
        switch self {
        case .array, .object: return true
        default:              return false
        }
    }

    var childCount: Int {
        switch self {
        case .array(let a):  return a.count
        case .object(let o): return o.count
        default:             return 0
        }
    }

    /// Value of the first member named `key` when this is an object.
    subscript(key: String) -> JSONValue? {
        guard case .object(let members) = self else { return nil }
        return members.first { $0.key == key }?.value
    }
}

struct JSONMember: Hashable, Sendable {
    let key: String
    let value: JSONValue
}

/// Parsed document with reference identity, so views can detect a new document in O(1)
/// instead of deep-comparing potentially huge values.
final class JSONDocument: Sendable {
    let value: JSONValue
    init(_ value: JSONValue) { self.value = value }
}

// MARK: - JSONPath

enum JSONPath {
    static let root = "$"

    static func child(_ parent: String, key: String) -> String {
        if isIdentifier(key) { return "\(parent).\(key)" }
        let escaped = key
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        return "\(parent)['\(escaped)']"
    }

    static func child(_ parent: String, index: Int) -> String {
        "\(parent)[\(index)]"
    }

    /// True when `path` is `ancestor` itself or lies below it.
    static func isDescendant(_ path: String, of ancestor: String) -> Bool {
        guard path.hasPrefix(ancestor) else { return false }
        let rest = path.dropFirst(ancestor.count)
        return rest.isEmpty || rest.hasPrefix(".") || rest.hasPrefix("[")
    }

    private static func isIdentifier(_ key: String) -> Bool {
        guard let first = key.unicodeScalars.first,
              first == "_" || first == "$" || CharacterSet.letters.contains(first)
        else { return false }
        return key.unicodeScalars.allSatisfy {
            $0 == "_" || $0 == "$" || CharacterSet.alphanumerics.contains($0)
        }
    }
}
