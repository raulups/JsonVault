// Lazily-expanded node used as NSOutlineView item. Children are built only when first needed,
// so opening a large document costs nothing until the user expands it.

import Foundation

final class JSONTreeItem: NSObject {
    enum Label {
        case key(String)
        case index(Int)
        case none
    }

    let label: Label
    let value: JSONValue
    let path: String
    private var cachedChildren: [JSONTreeItem]?

    init(label: Label, value: JSONValue, path: String) {
        self.label = label
        self.value = value
        self.path = path
    }

    static func root(_ value: JSONValue) -> JSONTreeItem {
        JSONTreeItem(label: .none, value: value, path: JSONPath.root)
    }

    var isExpandable: Bool { value.childCount > 0 }

    var children: [JSONTreeItem] {
        if let cachedChildren { return cachedChildren }
        let built: [JSONTreeItem]
        switch value {
        case .object(let members):
            built = members.map {
                JSONTreeItem(label: .key($0.key), value: $0.value, path: JSONPath.child(path, key: $0.key))
            }
        case .array(let items):
            built = items.enumerated().map {
                JSONTreeItem(label: .index($0.offset), value: $0.element, path: JSONPath.child(path, index: $0.offset))
            }
        default:
            built = []
        }
        cachedChildren = built
        return built
    }

    /// Direct child on the way to `target`, if any.
    func child(towards target: String) -> JSONTreeItem? {
        children.first { JSONPath.isDescendant(target, of: $0.path) }
    }
}
