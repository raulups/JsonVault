// Second-level folder inside a Project: Project → Feature → Entry

import Foundation

struct Feature: Identifiable, Codable, Equatable {
    let id: UUID
    var projectId: UUID
    var name: String
    var color: FolderColor
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), projectId: UUID, name: String, color: FolderColor = .gold, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.projectId = projectId
        self.name = name
        self.color = color
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    // Backward-compat: vaults saved before color field existed default to .gold
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = try c.decode(UUID.self, forKey: .id)
        projectId = try c.decode(UUID.self, forKey: .projectId)
        name      = try c.decode(String.self, forKey: .name)
        color     = (try? c.decode(FolderColor.self, forKey: .color)) ?? .gold
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }
}
