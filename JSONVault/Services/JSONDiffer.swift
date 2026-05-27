// JSONDiffer — structural diff between two JSONValue trees
import Foundation

enum JSONDiffer {

    // MARK: - Public

    /// Returns a `DiffResult` describing all structural differences between `lhs` and `rhs`.
    /// Each change carries the JSONPath, kind (added / removed / changed), and old/new values.
    static func diff(_ lhs: JSONValue, _ rhs: JSONValue) -> DiffResult {
        var changes: [DiffChange] = []
        walk(lhs: lhs, rhs: rhs, path: "$", into: &changes)
        return DiffResult(changes: changes)
    }

    // MARK: - Private

    private static func walk(
        lhs: JSONValue,
        rhs: JSONValue,
        path: String,
        into changes: inout [DiffChange]
    ) {
        switch (lhs, rhs) {
        case (.object(let l), .object(let r)):
            diffObjects(lhs: l, rhs: r, path: path, into: &changes)
        case (.array(let l), .array(let r)):
            diffArrays(lhs: l, rhs: r, path: path, into: &changes)
        default:
            if lhs != rhs {
                changes.append(DiffChange(path: path, kind: .changed, oldValue: lhs, newValue: rhs))
            }
        }
    }

    private static func diffObjects(
        lhs: [String: JSONValue],
        rhs: [String: JSONValue],
        path: String,
        into changes: inout [DiffChange]
    ) {
        let lhsKeys = Set(lhs.keys)
        let rhsKeys = Set(rhs.keys)

        for key in lhsKeys.subtracting(rhsKeys).sorted() {
            let childPath = "\(path).\(key)"
            changes.append(DiffChange(path: childPath, kind: .removed, oldValue: lhs[key], newValue: nil))
        }

        for key in rhsKeys.subtracting(lhsKeys).sorted() {
            let childPath = "\(path).\(key)"
            changes.append(DiffChange(path: childPath, kind: .added, oldValue: nil, newValue: rhs[key]))
        }

        for key in lhsKeys.intersection(rhsKeys).sorted() {
            guard let lv = lhs[key], let rv = rhs[key] else { continue }
            walk(lhs: lv, rhs: rv, path: "\(path).\(key)", into: &changes)
        }
    }

    private static func diffArrays(
        lhs: [JSONValue],
        rhs: [JSONValue],
        path: String,
        into changes: inout [DiffChange]
    ) {
        let sharedCount = min(lhs.count, rhs.count)

        for i in 0 ..< sharedCount {
            walk(lhs: lhs[i], rhs: rhs[i], path: "\(path)[\(i)]", into: &changes)
        }

        // Items present in lhs but not rhs — removed
        for i in sharedCount ..< lhs.count {
            changes.append(DiffChange(path: "\(path)[\(i)]", kind: .removed, oldValue: lhs[i], newValue: nil))
        }

        // Items present in rhs but not lhs — added
        for i in sharedCount ..< rhs.count {
            changes.append(DiffChange(path: "\(path)[\(i)]", kind: .added, oldValue: nil, newValue: rhs[i]))
        }
    }
}
