
import Foundation


struct DiffChange: Equatable {
    enum Kind: Equatable {
        case added, removed, changed
    }
    let path: String
    let kind: Kind
    let oldValue: JSONValue?
    let newValue: JSONValue?
}

struct DiffResult: Equatable {
    let changes: [DiffChange]
    var addedCount:   Int { changes.filter { $0.kind == .added   }.count }
    var removedCount: Int { changes.filter { $0.kind == .removed }.count }
    var changedCount: Int { changes.filter { $0.kind == .changed }.count }
}
