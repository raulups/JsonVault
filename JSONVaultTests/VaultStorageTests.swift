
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

    // MARK: - Export / Import

    func testExportProducesValidJSON() async throws {
        try await storage.saveEntry(makeEntry(title: "E1"))
        try await storage.saveEntry(makeEntry(title: "E2"))
        let data = try await storage.exportVault()
        XCTAssertFalse(data.isEmpty)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([Entry].self, from: data)
        XCTAssertEqual(decoded.count, 2)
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

    // MARK: - Helpers

    private func makeEntry(title: String) -> Entry {
        Entry(title: title, cleaned: "{}")
    }
}
