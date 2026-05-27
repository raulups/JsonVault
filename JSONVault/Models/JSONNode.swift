// JSONNode — tree node for the collapsible JSON tree view (Step D/E)
import Foundation

/// A node in the display tree produced from a JSONValue.
struct JSONNode: Identifiable {
    let id: UUID
    let key: String?       // nil for array elements
    let value: JSONValue
    let path: String       // JSONPath string, e.g. "$.foo.bar[0]"
    let depth: Int
    var isExpanded: Bool
    var children: [JSONNode]

    var isLeaf: Bool {
        switch value {
        case .array(let a):  return a.isEmpty
        case .object(let o): return o.isEmpty
        default:             return true
        }
    }
}
