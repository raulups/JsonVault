// Structural JSON diff. Objects are matched by key; arrays are aligned with an LCS so an
// insertion does not mark every following element as changed.

import Foundation

enum JSONDiffer {

    /// Arrays larger than this (lhs × rhs) fall back to index alignment to bound cost.
    static let maxAlignmentCells = 1_000_000

    // MARK: - Public

    static func diff(_ lhs: JSONValue, _ rhs: JSONValue) -> DiffResult {
        var changes: [DiffChange] = []
        walk(lhs, rhs, lhsPath: JSONPath.root, rhsPath: JSONPath.root, into: &changes)
        return DiffResult(changes: changes)
    }

    // MARK: - Walk

    private static func walk(
        _ lhs: JSONValue, _ rhs: JSONValue,
        lhsPath: String, rhsPath: String,
        into changes: inout [DiffChange]
    ) {
        switch (lhs, rhs) {
        case (.object(let l), .object(let r)):
            diffObjects(l, r, lhsPath: lhsPath, rhsPath: rhsPath, into: &changes)
        case (.array(let l), .array(let r)):
            diffArrays(l, r, lhsPath: lhsPath, rhsPath: rhsPath, into: &changes)
        default:
            if !leafEqual(lhs, rhs) {
                changes.append(DiffChange(kind: .changed, lhsPath: lhsPath, rhsPath: rhsPath,
                                          oldValue: lhs, newValue: rhs))
            }
        }
    }

    /// Numbers compare by value so 1 and 1.0 are not reported as different.
    private static func leafEqual(_ lhs: JSONValue, _ rhs: JSONValue) -> Bool {
        if case .number(let a) = lhs, case .number(let b) = rhs {
            if a == b { return true }
            guard let da = Double(a), let db = Double(b) else { return false }
            return da == db
        }
        return lhs == rhs
    }

    // MARK: - Objects

    private static func diffObjects(
        _ lhs: [JSONMember], _ rhs: [JSONMember],
        lhsPath: String, rhsPath: String,
        into changes: inout [DiffChange]
    ) {
        let lhsByKey = Dictionary(lhs.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
        let rhsByKey = Dictionary(rhs.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
        var visited = Set<String>()

        for member in lhs where visited.insert(member.key).inserted {
            let lp = JSONPath.child(lhsPath, key: member.key)
            let rp = JSONPath.child(rhsPath, key: member.key)
            let lv = lhsByKey[member.key] ?? member.value
            if let rv = rhsByKey[member.key] {
                walk(lv, rv, lhsPath: lp, rhsPath: rp, into: &changes)
            } else {
                changes.append(DiffChange(kind: .removed, lhsPath: lp, rhsPath: rhsPath,
                                          oldValue: lv, newValue: nil))
            }
        }
        for member in rhs where lhsByKey[member.key] == nil && visited.insert(member.key).inserted {
            changes.append(DiffChange(kind: .added, lhsPath: lhsPath,
                                      rhsPath: JSONPath.child(rhsPath, key: member.key),
                                      oldValue: nil, newValue: rhsByKey[member.key] ?? member.value))
        }
    }

    // MARK: - Arrays

    private enum Step {
        case match(Int, Int)
        case delete(Int)
        case insert(Int)
    }

    private static func diffArrays(
        _ lhs: [JSONValue], _ rhs: [JSONValue],
        lhsPath: String, rhsPath: String,
        into changes: inout [DiffChange]
    ) {
        var pendingDeletes: [Int] = []
        var pendingInserts: [Int] = []

        func flushGap() {
            // Pair deletions with insertions positionally: an edited element is a change, not -/+.
            let paired = min(pendingDeletes.count, pendingInserts.count)
            for k in 0..<paired {
                let i = pendingDeletes[k], j = pendingInserts[k]
                walk(lhs[i], rhs[j],
                     lhsPath: JSONPath.child(lhsPath, index: i),
                     rhsPath: JSONPath.child(rhsPath, index: j),
                     into: &changes)
            }
            for i in pendingDeletes.dropFirst(paired) {
                changes.append(DiffChange(kind: .removed, lhsPath: JSONPath.child(lhsPath, index: i),
                                          rhsPath: rhsPath, oldValue: lhs[i], newValue: nil))
            }
            for j in pendingInserts.dropFirst(paired) {
                changes.append(DiffChange(kind: .added, lhsPath: lhsPath,
                                          rhsPath: JSONPath.child(rhsPath, index: j),
                                          oldValue: nil, newValue: rhs[j]))
            }
            pendingDeletes.removeAll()
            pendingInserts.removeAll()
        }

        for step in alignment(lhs, rhs) {
            switch step {
            case .match:          flushGap()
            case .delete(let i):  pendingDeletes.append(i)
            case .insert(let j):  pendingInserts.append(j)
            }
        }
        flushGap()
    }

    /// Edit script between two arrays: common prefix/suffix trimmed, LCS on the middle.
    private static func alignment(_ lhs: [JSONValue], _ rhs: [JSONValue]) -> [Step] {
        var prefix = 0
        while prefix < lhs.count, prefix < rhs.count, lhs[prefix] == rhs[prefix] { prefix += 1 }
        var lhsEnd = lhs.count, rhsEnd = rhs.count
        while lhsEnd > prefix, rhsEnd > prefix, lhs[lhsEnd - 1] == rhs[rhsEnd - 1] {
            lhsEnd -= 1
            rhsEnd -= 1
        }

        var steps: [Step] = (0..<prefix).map { .match($0, $0) }
        let n = lhsEnd - prefix, m = rhsEnd - prefix

        if n * m > maxAlignmentCells {
            // Index alignment: pair what overlaps, the rest is deleted/inserted.
            for k in 0..<max(n, m) {
                if k < n { steps.append(.delete(prefix + k)) }
                if k < m { steps.append(.insert(prefix + k)) }
            }
        } else if n > 0 || m > 0 {
            steps.append(contentsOf: lcsSteps(lhs, rhs, offset: prefix, n: n, m: m))
        }

        let suffixCount = lhs.count - lhsEnd
        for k in 0..<suffixCount { steps.append(.match(lhsEnd + k, rhsEnd + k)) }
        return steps
    }

    private static func lcsSteps(_ lhs: [JSONValue], _ rhs: [JSONValue], offset: Int, n: Int, m: Int) -> [Step] {
        let lh = (0..<n).map { lhs[offset + $0].hashValue }
        let rh = (0..<m).map { rhs[offset + $0].hashValue }
        func equal(_ i: Int, _ j: Int) -> Bool {
            lh[i] == rh[j] && lhs[offset + i] == rhs[offset + j]
        }

        // table[i][j] = LCS length of lhs[i...] and rhs[j...]
        let width = m + 1
        var table = [Int32](repeating: 0, count: (n + 1) * width)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    table[i * width + j] = equal(i, j)
                        ? table[(i + 1) * width + j + 1] + 1
                        : max(table[(i + 1) * width + j], table[i * width + j + 1])
                }
            }
        }

        var steps: [Step] = []
        var i = 0, j = 0
        while i < n && j < m {
            if equal(i, j) {
                steps.append(.match(offset + i, offset + j))
                i += 1; j += 1
            } else if table[(i + 1) * width + j] >= table[i * width + j + 1] {
                steps.append(.delete(offset + i)); i += 1
            } else {
                steps.append(.insert(offset + j)); j += 1
            }
        }
        while i < n { steps.append(.delete(offset + i)); i += 1 }
        while j < m { steps.append(.insert(offset + j)); j += 1 }
        return steps
    }
}
