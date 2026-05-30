
import Foundation

struct JSONNode: Identifiable, Sendable {
    let key: String?        
    let value: JSONValue
    let path: String        
    let depth: Int
    let children: [JSONNode]

    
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

    
    static func allContainerPaths(_ node: JSONNode) -> Set<String> {
        guard !node.isLeaf else { return [] }
        var paths: Set<String> = [node.path]
        for child in node.children {
            paths.formUnion(allContainerPaths(child))
        }
        return paths
    }

    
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
