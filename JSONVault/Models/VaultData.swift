// Top-level persisted structure for vault.json (schema v2)
// v1 was a bare [Entry] array — VaultStorage handles migration automatically.

import Foundation

struct VaultData: Codable {
    var schemaVersion: Int = 2
    var projects: [Project]
    var features: [Feature]
    var entries: [Entry]

    init(projects: [Project] = [], features: [Feature] = [], entries: [Entry] = []) {
        self.projects = projects
        self.features = features
        self.entries = entries
    }
}
