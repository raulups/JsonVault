// VaultStorage — atomic read/write of vault entries to Application Support
// Path: ~/Library/Application Support/JSON Vault/vault.json
import Foundation
import os.log

actor VaultStorage {
    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "VaultStorage")
    private let fileManager = FileManager.default
    private let vaultURL: URL

    enum StorageError: LocalizedError {
        case directoryCreationFailed
        case readFailed(Error)
        case writeFailed(Error)
        case decodeFailed(Error)
        case encodeFailed(Error)
        case notFound

        var errorDescription: String? {
            switch self {
            case .directoryCreationFailed: return "Could not create vault directory"
            case .readFailed(let e):       return "Read failed: \(e.localizedDescription)"
            case .writeFailed(let e):      return "Write failed: \(e.localizedDescription)"
            case .decodeFailed(let e):     return "Decode failed: \(e.localizedDescription)"
            case .encodeFailed(let e):     return "Encode failed: \(e.localizedDescription)"
            case .notFound:                return "Entry not found"
            }
        }
    }

    // MARK: - Init

    init() throws {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let vaultDir = appSupport.appendingPathComponent("JSON Vault")
        self.vaultURL = vaultDir.appendingPathComponent("vault.json")
        if !fm.fileExists(atPath: vaultDir.path) {
            do {
                try fm.createDirectory(at: vaultDir, withIntermediateDirectories: true)
            } catch {
                throw StorageError.directoryCreationFailed
            }
        }
    }

    /// Testing-only init that writes to a custom path.
    init(vaultURL: URL) throws {
        self.vaultURL = vaultURL
        let fm = FileManager.default
        let dir = vaultURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            } catch {
                throw StorageError.directoryCreationFailed
            }
        }
    }

    // MARK: - Read

    func loadEntries() throws -> [Entry] {
        guard fileManager.fileExists(atPath: vaultURL.path) else { return [] }
        do {
            let data = try Data(contentsOf: vaultURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([Entry].self, from: data)
        } catch let e as DecodingError {
            logger.error("Decode failed: \(e)")
            throw StorageError.decodeFailed(e)
        } catch {
            logger.error("Read failed: \(error)")
            throw StorageError.readFailed(error)
        }
    }

    func getEntry(id: UUID) throws -> Entry? {
        try loadEntries().first { $0.id == id }
    }

    // MARK: - Write

    @discardableResult
    func saveEntry(_ entry: Entry) throws -> Entry {
        var entries = try loadEntries()
        entries.removeAll { $0.id == entry.id }
        entries.insert(entry, at: 0)
        try writeEntries(entries)
        logger.info("Saved entry '\(entry.title)'")
        return entry
    }

    @discardableResult
    func updateEntry(
        id: UUID,
        title: String? = nil,
        starred: Bool? = nil,
        tags: [String]? = nil
    ) throws -> Entry {
        var entries = try loadEntries()
        guard let index = entries.firstIndex(where: { $0.id == id }) else {
            throw StorageError.notFound
        }
        var updated = entries[index]
        if let title   { updated.title   = title }
        if let starred { updated.starred = starred }
        if let tags    { updated.tags    = tags }
        updated.updatedAt = .now
        entries[index] = updated
        try writeEntries(entries)
        logger.info("Updated entry \(id)")
        return updated
    }

    func deleteEntry(id: UUID) throws {
        var entries = try loadEntries()
        entries.removeAll { $0.id == id }
        try writeEntries(entries)
        logger.info("Deleted entry \(id)")
    }

    // MARK: - Export / Import

    /// Encodes all entries to JSON data suitable for export.
    func exportVault() throws -> Data {
        try encode(try loadEntries())
    }

    /// Merges imported entries by id, inserting only those not already present.
    /// Returns the count of newly added entries.
    @discardableResult
    func importVault(from data: Data) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let imported = try decoder.decode([Entry].self, from: data)
            var existing = try loadEntries()
            let existingIDs = Set(existing.map(\.id))
            let newEntries = imported.filter { !existingIDs.contains($0.id) }
            existing.append(contentsOf: newEntries)
            existing.sort { $0.updatedAt > $1.updatedAt }
            try writeEntries(existing)
            logger.info("Imported \(newEntries.count) new entries")
            return newEntries.count
        } catch let e as DecodingError {
            throw StorageError.decodeFailed(e)
        }
    }

    // MARK: - Private

    private func writeEntries(_ entries: [Entry]) throws {
        let data = try encode(entries)
        let tempURL = vaultURL.appendingPathExtension("tmp")
        do {
            try data.write(to: tempURL, options: .atomic)
        } catch {
            throw StorageError.writeFailed(error)
        }
        do {
            _ = try fileManager.replaceItemAt(vaultURL, withItemAt: tempURL)
        } catch {
            // First write: destination does not exist yet, promote temp to final.
            do {
                try fileManager.moveItem(at: tempURL, to: vaultURL)
            } catch let moveError {
                try? fileManager.removeItem(at: tempURL)
                throw StorageError.writeFailed(moveError)
            }
        }
    }

    private func encode(_ entries: [Entry]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            return try encoder.encode(entries)
        } catch {
            throw StorageError.encodeFailed(error)
        }
    }
}
