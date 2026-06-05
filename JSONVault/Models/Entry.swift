
import Foundation
import CoreTransferable

struct Entry: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var cleaned: String
    var rawValue: JSONValue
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
        rawValue: JSONValue,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        starred: Bool = false,
        tags: [String] = [],
        featureId: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.cleaned = cleaned
        self.rawValue = rawValue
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
