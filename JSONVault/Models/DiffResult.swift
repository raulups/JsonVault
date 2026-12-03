// Structural diff between two JSON values, with per-pane highlight indexes.

import Foundation

struct DiffChange: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case added, removed, changed
    }
    let kind: Kind
    /// Location in the left document. For `.added`, the left container where it would go.
    let lhsPath: String
    /// Location in the right document. For `.removed`, the right container it disappeared from.
    let rhsPath: String
    let oldValue: JSONValue?
    let newValue: JSONValue?
}

/// What a single pane needs to paint: exact rows that changed and containers that hold changes.
struct DiffHighlights: Equatable, Sendable {
    var kinds: [String: DiffChange.Kind] = [:]
    var containersWithChanges: Set<String> = []

    static let empty = DiffHighlights()
}

struct DiffResult: Equatable, Sendable {
    let changes: [DiffChange]
    let lhs: DiffHighlights
    let rhs: DiffHighlights
    let addedCount: Int
    let removedCount: Int
    let changedCount: Int

    init(changes: [DiffChange]) {
        self.changes = changes
        var lhs = DiffHighlights()
        var rhs = DiffHighlights()
        var added = 0, removed = 0, changed = 0
        for change in changes {
            switch change.kind {
            case .added:
                added += 1
                rhs.kinds[change.rhsPath] = .added
                Self.markAncestors(of: change.lhsPath, includingSelf: true, in: &lhs)
                Self.markAncestors(of: change.rhsPath, includingSelf: false, in: &rhs)
            case .removed:
                removed += 1
                lhs.kinds[change.lhsPath] = .removed
                Self.markAncestors(of: change.lhsPath, includingSelf: false, in: &lhs)
                Self.markAncestors(of: change.rhsPath, includingSelf: true, in: &rhs)
            case .changed:
                changed += 1
                lhs.kinds[change.lhsPath] = .changed
                rhs.kinds[change.rhsPath] = .changed
                Self.markAncestors(of: change.lhsPath, includingSelf: false, in: &lhs)
                Self.markAncestors(of: change.rhsPath, includingSelf: false, in: &rhs)
            }
        }
        self.lhs = lhs
        self.rhs = rhs
        self.addedCount = added
        self.removedCount = removed
        self.changedCount = changed
    }

    var isEmpty: Bool { changes.isEmpty }

    /// Walks up a JSONPath ("$.a['b c'][2]") inserting every ancestor container.
    private static func markAncestors(of path: String, includingSelf: Bool, in highlights: inout DiffHighlights) {
        var current = Substring(path)
        if includingSelf { highlights.containersWithChanges.insert(path) }
        while let cut = parentCut(current) {
            current = current[..<cut]
            let inserted = highlights.containersWithChanges.insert(String(current)).inserted
            if !inserted { break } // ancestors above are already marked
        }
    }

    /// Index where the last path component starts, or nil at the root.
    private static func parentCut(_ path: Substring) -> Substring.Index? {
        guard path.count > 1 else { return nil }
        var inQuotes = false
        var lastCut: Substring.Index?
        var idx = path.startIndex
        while idx < path.endIndex {
            let c = path[idx]
            if inQuotes {
                if c == "\\" {
                    idx = path.index(after: idx)
                } else if c == "'" {
                    inQuotes = false
                }
            } else if c == "'" {
                inQuotes = true
            } else if c == "." || c == "[" {
                lastCut = idx
            }
            if idx < path.endIndex { idx = path.index(after: idx) }
        }
        return lastCut
    }
}
