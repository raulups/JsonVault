// Second-level folder inside a Project: Project → Feature → Entry

import Foundation

struct Feature: Identifiable, Codable, Equatable {
    let id: UUID
    var projectId: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), projectId: UUID, name: String, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.projectId = projectId
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
