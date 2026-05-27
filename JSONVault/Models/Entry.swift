// Entry — a stored JSON payload in the vault
import Foundation
import CoreTransferable

struct Entry: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var cleaned: String       // Pretty-printed JSON string
    var rawValue: JSONValue   // Parsed structure for diffing / tree view
    var size: Int             // Byte count of the cleaned UTF-8 string
    var createdAt: Date
    var updatedAt: Date
    var starred: Bool
    var tags: [String]

    init(
        id: UUID = UUID(),
        title: String,
        cleaned: String,
        rawValue: JSONValue,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        starred: Bool = false,
        tags: [String] = []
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
    }
}

// MARK: - Transferable

extension Entry: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
