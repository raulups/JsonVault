// JSONNode — tree node for the collapsible JSON tree view
import Foundation

struct JSONNode: Identifiable, Sendable {
    let key: String?        // nil for root node
    let value: JSONValue
    let path: String        // JSONPath, e.g. "$.foo.bar[0]"
    let depth: Int
    let children: [JSONNode]

    // Stable identity = path. Critical for SwiftUI performance:
    // using UUID() here causes every rebuild to invalidate every row.
    var id: String { path }

    var isLeaf: Bool {
        switch value {
        case .array(let a):  return a.isEmpty
        case .object(let o): return o.isEmpty
        default:             return true
        }
    }
}

// MARK: - Convenience

extension JSONNode {
    /// Bridge from JSONSerialization `Any?` output → JSONNode tree.
    static func fromAny(_ any: Any?) -> JSONNode {
        let value = any.map { JSONValue.from(any: $0) } ?? .null
        return JSONTreeBuilder.build(value: value)
    }
}

// MARK: - Builder

enum JSONTreeBuilder {
    static func build(
        value: JSONValue,
        key: String? = nil,
        path: String = "$",
        depth: Int = 0
    ) -> JSONNode {
        let children: [JSONNode]
        switch value {
        case .object(let dict):
            children = dict.keys.sorted().map { k in
                build(value: dict[k] ?? .null, key: k, path: "\(path).\(k)", depth: depth + 1)
            }
        case .array(let arr):
            children = arr.enumerated().map { i, v in
                build(value: v, key: "[\(i)]", path: "\(path)[\(i)]", depth: depth + 1)
            }
        default:
            children = []
        }
        return JSONNode(key: key, value: value, path: path, depth: depth, children: children)
    }

    /// Returns paths of all non-leaf nodes (used to start fully expanded).
    static func allContainerPaths(_ node: JSONNode) -> Set<String> {
        guard !node.isLeaf else { return [] }
        var paths: Set<String> = [node.path]
        for child in node.children {
            paths.formUnion(allContainerPaths(child))
        }
        return paths
    }

    /// Flattens the tree to only the rows that are currently visible.
    static func visibleNodes(roots: [JSONNode], expanded: Set<String>) -> [JSONNode] {
        var result = [JSONNode]()
        for node in roots {
            result.append(node)
            if !node.isLeaf && expanded.contains(node.path) {
                result.append(contentsOf: visibleNodes(roots: node.children, expanded: expanded))
            }
        }
        return result
    }
}
