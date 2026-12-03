// A saved JSON payload. `cleaned` is the single source of truth; it is parsed on demand.
// Older vault files also stored a `rawValue` key, which is ignored when decoding.

import Foundation
import CoreTransferable

struct Entry: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var cleaned: String
    var size: Int
    var createdAt: Date
    var updatedAt: Date
    var starred: Bool
    var tags: [String]
    var featureId: UUID?     // nil = unorganized

    init(
        id: UUID = UUID(),
        title: String,
        cleaned: String,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        starred: Bool = false,
        tags: [String] = [],
        featureId: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.cleaned = cleaned
        self.size = cleaned.utf8.count
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.starred = starred
        self.tags = tags
        self.featureId = featureId
    }
}

// MARK: - Transferable

extension Entry: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
