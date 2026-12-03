
import XCTest
@testable import JSONVault

final class VaultStorageTests: XCTestCase {
    private var tempDir: URL!
    private var storage: VaultStorage!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let vaultURL = tempDir.appendingPathComponent("vault.json")
        storage = try VaultStorage(vaultURL: vaultURL)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempDir)
        storage = nil
    }

    // MARK: - Empty state

    func testLoadEntriesReturnsEmptyWhenNoFile() async throws {
        let entries = try await storage.loadEntries()
        XCTAssertTrue(entries.isEmpty)
    }

    // MARK: - Save & Load

    func testSaveAndLoadRoundtrip() async throws {
        let entry = makeEntry(title: "Test")
        try await storage.saveEntry(entry)
        let loaded = try await storage.loadEntries()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].id, entry.id)
        XCTAssertEqual(loaded[0].title, "Test")
    }

    func testSaveInsertsAtHead() async throws {
        let first  = makeEntry(title: "First")
        let second = makeEntry(title: "Second")
        try await storage.saveEntry(first)
        try await storage.saveEntry(second)
        let entries = try await storage.loadEntries()
        XCTAssertEqual(entries[0].title, "Second")
    }

    func testSaveUpdatesExistingEntry() async throws {
        var entry = makeEntry(title: "Original")
        try await storage.saveEntry(entry)
        entry.title = "Updated"
        try await storage.saveEntry(entry)
        let entries = try await storage.loadEntries()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].title, "Updated")
    }

    // MARK: - GetEntry

    func testGetEntryReturnsCorrectEntry() async throws {
        let entry = makeEntry(title: "Find me")
        try await storage.saveEntry(entry)
        let found = try await storage.getEntry(id: entry.id)
        XCTAssertEqual(found?.title, "Find me")
    }

    func testGetEntryReturnsNilForUnknownID() async throws {
        let found = try await storage.getEntry(id: UUID())
        XCTAssertNil(found)
    }

    // MARK: - Update

    func testUpdateTitle() async throws {
        let entry = makeEntry(title: "Old")
        try await storage.saveEntry(entry)
        let updated = try await storage.updateEntry(id: entry.id, title: "New")
        XCTAssertEqual(updated.title, "New")
        let reloaded = try await storage.loadEntries()
        XCTAssertEqual(reloaded[0].title, "New")
    }

    func testUpdateStarred() async throws {
        let entry = makeEntry(title: "Star me")
        try await storage.saveEntry(entry)
        let updated = try await storage.updateEntry(id: entry.id, starred: true)
        XCTAssertTrue(updated.starred)
    }

    func testUpdateNonExistentEntryThrowsNotFound() async throws {
        do {
            _ = try await storage.updateEntry(id: UUID(), title: "X")
            XCTFail("Expected notFound error")
        } catch VaultStorage.StorageError.notFound {
        }
    }

    // MARK: - Delete

    func testDeleteRemovesEntry() async throws {
        let entry = makeEntry(title: "Delete me")
        try await storage.saveEntry(entry)
        try await storage.deleteEntry(id: entry.id)
        let entries = try await storage.loadEntries()
        XCTAssertTrue(entries.isEmpty)
    }

    func testDeleteUnknownIDIsIdempotent() async throws {
        let entry = makeEntry(title: "Keep me")
        try await storage.saveEntry(entry)
        try await storage.deleteEntry(id: UUID())
        let entries = try await storage.loadEntries()
        XCTAssertEqual(entries.count, 1)
    }

    // MARK: - Project CRUD

    func testCreateProject() async throws {
        let project = try await storage.createProject(name: "My Project")
        XCTAssertEqual(project.name, "My Project")
        let vault = try await storage.loadAll()
        XCTAssertEqual(vault.projects.count, 1)
        XCTAssertEqual(vault.projects[0].id, project.id)
    }

    func testRenameProject() async throws {
        let project = try await storage.createProject(name: "Old")
        let updated = try await storage.updateProject(id: project.id, name: "New")
        XCTAssertEqual(updated.name, "New")
        let vault = try await storage.loadAll()
        XCTAssertEqual(vault.projects[0].name, "New")
    }

    func testDeleteProjectCascadesToFeatures() async throws {
        let project = try await storage.createProject(name: "P")
        let feature = try await storage.createFeature(name: "F", projectId: project.id)
        let entry = makeEntry(title: "E", featureId: feature.id)
        try await storage.saveEntry(entry)

        try await storage.deleteProject(id: project.id)

        let vault = try await storage.loadAll()
        XCTAssertTrue(vault.projects.isEmpty)
        XCTAssertTrue(vault.features.isEmpty)
        // Entry is unlinked but not deleted
        XCTAssertEqual(vault.entries.count, 1)
        XCTAssertNil(vault.entries[0].featureId)
    }

    // MARK: - Feature CRUD

    func testCreateFeature() async throws {
        let project = try await storage.createProject(name: "P")
        let feature = try await storage.createFeature(name: "Auth", projectId: project.id)
        XCTAssertEqual(feature.projectId, project.id)
        let vault = try await storage.loadAll()
        XCTAssertEqual(vault.features.count, 1)
    }

    func testCreateFeatureInUnknownProjectThrows() async throws {
        do {
            _ = try await storage.createFeature(name: "F", projectId: UUID())
            XCTFail("Expected notFound")
        } catch VaultStorage.StorageError.notFound {
        }
    }

    func testDeleteFeatureUnlinksEntries() async throws {
        let project = try await storage.createProject(name: "P")
        let feature = try await storage.createFeature(name: "F", projectId: project.id)
        let entry = makeEntry(title: "E", featureId: feature.id)
        try await storage.saveEntry(entry)

        try await storage.deleteFeature(id: feature.id)

        let vault = try await storage.loadAll()
        XCTAssertTrue(vault.features.isEmpty)
        XCTAssertEqual(vault.entries.count, 1)
        XCTAssertNil(vault.entries[0].featureId)
    }

    func testMoveFeatureToAnotherProject() async throws {
        let p1 = try await storage.createProject(name: "P1")
        let p2 = try await storage.createProject(name: "P2")
        let feature = try await storage.createFeature(name: "F", projectId: p1.id)
        let moved = try await storage.moveFeature(id: feature.id, toProject: p2.id)
        XCTAssertEqual(moved.projectId, p2.id)
    }

    // MARK: - Entry move

    func testMoveEntry() async throws {
        let project = try await storage.createProject(name: "P")
        let feature = try await storage.createFeature(name: "F", projectId: project.id)
        let entry = makeEntry(title: "E")
        try await storage.saveEntry(entry)
        XCTAssertNil(entry.featureId)

        let moved = try await storage.moveEntry(id: entry.id, toFeature: feature.id)
        XCTAssertEqual(moved.featureId, feature.id)

        let unlinked = try await storage.moveEntry(id: entry.id, toFeature: nil)
        XCTAssertNil(unlinked.featureId)
    }

    // MARK: - Schema migration v1 → v2

    func testMigrationFromLegacyEntryArray() async throws {
        // Write a v1 vault (bare [Entry] array) directly to the file
        let legacyEntry = makeEntry(title: "Legacy")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let legacyData = try encoder.encode([legacyEntry])

        let vaultURL = tempDir.appendingPathComponent("vault.json")
        try legacyData.write(to: vaultURL)

        // Load via storage — should auto-migrate
        let vault = try await storage.loadAll()
        XCTAssertEqual(vault.schemaVersion, 2)
        XCTAssertEqual(vault.entries.count, 1)
        XCTAssertEqual(vault.entries[0].title, "Legacy")
        XCTAssertTrue(vault.projects.isEmpty)
        XCTAssertTrue(vault.features.isEmpty)

        // Second load should decode v2 directly (no migration loop)
        let vault2 = try await storage.loadAll()
        XCTAssertEqual(vault2.entries.count, 1)
    }

    // MARK: - Export / Import

    func testExportProducesVaultData() async throws {
        let project = try await storage.createProject(name: "P")
        let feature = try await storage.createFeature(name: "F", projectId: project.id)
        let entry = makeEntry(title: "E", featureId: feature.id)
        try await storage.saveEntry(entry)

        let data = try await storage.exportVault()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(VaultData.self, from: data)
        XCTAssertEqual(decoded.projects.count, 1)
        XCTAssertEqual(decoded.features.count, 1)
        XCTAssertEqual(decoded.entries.count, 1)
    }

    func testImportAddsNewEntries() async throws {
        let entry = makeEntry(title: "Imported")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode([entry])
        let count = try await storage.importVault(from: data)
        XCTAssertEqual(count, 1)
        let entries = try await storage.loadEntries()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].title, "Imported")
    }

    func testImportSkipsDuplicateIDs() async throws {
        let entry = makeEntry(title: "Original")
        try await storage.saveEntry(entry)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode([entry])
        let count = try await storage.importVault(from: data)
        XCTAssertEqual(count, 0)
        let entries = try await storage.loadEntries()
        XCTAssertEqual(entries.count, 1)
    }

    // MARK: - Legacy format

    /// Vaults written by earlier versions also stored a `rawValue` key; they must still load.
    func testImportsLegacyEntriesWithRawValue() async throws {
        let legacy = """
        [{"id":"6F1B2C3D-0000-4000-8000-000000000001","title":"Old","cleaned":"{\\n  \\"a\\" : 1\\n}",
          "rawValue":{"a":1},"size":14,"createdAt":"2026-05-26T10:00:00Z",
          "updatedAt":"2026-05-26T10:00:00Z","starred":false,"tags":[]}]
        """
        let count = try await storage.importVault(from: Data(legacy.utf8))
        XCTAssertEqual(count, 1)
        let entries = try await storage.loadEntries()
        XCTAssertEqual(entries.first?.title, "Old")
        XCTAssertEqual(try JSONParser.parse(entries.first?.cleaned ?? ""), .object([JSONMember(key: "a", value: .number("1"))]))
    }

    func testImportVaultDataMergesProjectsAndFeatures() async throws {
        let vaultToImport = VaultData(
            projects: [Project(name: "Imported Project")],
            features: [],
            entries: [makeEntry(title: "E")]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(vaultToImport)

        let count = try await storage.importVault(from: data)
        XCTAssertEqual(count, 1)
        let vault = try await storage.loadAll()
        XCTAssertEqual(vault.projects.count, 1)
        XCTAssertEqual(vault.entries.count, 1)
    }

    // MARK: - Helpers

    private func makeEntry(title: String, featureId: UUID? = nil) -> Entry {
        Entry(title: title, cleaned: "{}", featureId: featureId)
    }
}
