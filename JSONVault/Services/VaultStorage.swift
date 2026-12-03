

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

    // MARK: - Load all

    func loadAll() throws -> VaultData {
        guard fileManager.fileExists(atPath: vaultURL.path) else { return VaultData() }
        let data: Data
        do { data = try Data(contentsOf: vaultURL) }
        catch { throw StorageError.readFailed(error) }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // Try v2 format first
        if let vaultData = try? decoder.decode(VaultData.self, from: data) {
            return vaultData
        }

        // Migrate from v1 ([Entry] bare array)
        do {
            let legacyEntries = try decoder.decode([Entry].self, from: data)
            let migrated = VaultData(projects: [], features: [], entries: legacyEntries)
            try writeVaultData(migrated)
            logger.info("Migrated vault from schema v1 → v2 (\(legacyEntries.count) entries)")
            return migrated
        } catch let e as DecodingError {
            throw StorageError.decodeFailed(e)
        } catch {
            throw StorageError.readFailed(error)
        }
    }

    // MARK: - Legacy compat

    func loadEntries() throws -> [Entry] {
        try loadAll().entries
    }

    func getEntry(id: UUID) throws -> Entry? {
        try loadEntries().first { $0.id == id }
    }

    // MARK: - Entry CRUD

    @discardableResult
    func saveEntry(_ entry: Entry) throws -> Entry {
        var vault = try loadAll()
        vault.entries.removeAll { $0.id == entry.id }
        vault.entries.insert(entry, at: 0)
        try writeVaultData(vault)
        logger.info("Saved entry '\(entry.title)'")
        return entry
    }

    @discardableResult
    func updateEntry(
        id: UUID,
        title: String? = nil,
        starred: Bool? = nil,
        tags: [String]? = nil,
        featureId: UUID?? = nil   // Double optional: nil = don't change, .some(nil) = clear
    ) throws -> Entry {
        var vault = try loadAll()
        guard let index = vault.entries.firstIndex(where: { $0.id == id }) else {
            throw StorageError.notFound
        }
        var updated = vault.entries[index]
        if let title    { updated.title   = title }
        if let starred  { updated.starred = starred }
        if let tags     { updated.tags    = tags }
        if let featureId { updated.featureId = featureId }
        updated.updatedAt = .now
        vault.entries[index] = updated
        try writeVaultData(vault)
        logger.info("Updated entry \(id)")
        return updated
    }

    func deleteEntry(id: UUID) throws {
        var vault = try loadAll()
        vault.entries.removeAll { $0.id == id }
        try writeVaultData(vault)
        logger.info("Deleted entry \(id)")
    }

    @discardableResult
    func moveEntry(id: UUID, toFeature featureId: UUID?) throws -> Entry {
        return try updateEntry(id: id, featureId: .some(featureId))
    }

    // MARK: - Project CRUD

    @discardableResult
    func createProject(name: String) throws -> Project {
        var vault = try loadAll()
        let project = Project(name: name)
        vault.projects.append(project)
        try writeVaultData(vault)
        logger.info("Created project '\(name)'")
        return project
    }

    @discardableResult
    func updateProject(id: UUID, name: String? = nil, color: FolderColor? = nil) throws -> Project {
        var vault = try loadAll()
        guard let index = vault.projects.firstIndex(where: { $0.id == id }) else {
            throw StorageError.notFound
        }
        if let name  { vault.projects[index].name  = name }
        if let color { vault.projects[index].color = color }
        vault.projects[index].updatedAt = .now
        let updated = vault.projects[index]
        try writeVaultData(vault)
        return updated
    }

    // Cascade: deletes features + unassigns entries (sets featureId = nil)
    func deleteProject(id: UUID) throws {
        var vault = try loadAll()
        let featureIds = Set(vault.features.filter { $0.projectId == id }.map(\.id))
        vault.projects.removeAll { $0.id == id }
        vault.features.removeAll { $0.projectId == id }
        for i in vault.entries.indices where featureIds.contains(vault.entries[i].featureId ?? UUID()) {
            vault.entries[i].featureId = nil
        }
        try writeVaultData(vault)
        logger.info("Deleted project \(id) (cascade: \(featureIds.count) features unlinked)")
    }

    // MARK: - Feature CRUD

    @discardableResult
    func createFeature(name: String, projectId: UUID) throws -> Feature {
        var vault = try loadAll()
        guard vault.projects.contains(where: { $0.id == projectId }) else {
            throw StorageError.notFound
        }
        let feature = Feature(projectId: projectId, name: name)
        vault.features.append(feature)
        try writeVaultData(vault)
        logger.info("Created feature '\(name)' in project \(projectId)")
        return feature
    }

    @discardableResult
    func updateFeature(id: UUID, name: String? = nil, color: FolderColor? = nil) throws -> Feature {
        var vault = try loadAll()
        guard let index = vault.features.firstIndex(where: { $0.id == id }) else {
            throw StorageError.notFound
        }
        if let name  { vault.features[index].name  = name }
        if let color { vault.features[index].color = color }
        vault.features[index].updatedAt = .now
        let updated = vault.features[index]
        try writeVaultData(vault)
        return updated
    }

    @discardableResult
    func moveFeature(id: UUID, toProject projectId: UUID) throws -> Feature {
        var vault = try loadAll()
        guard let index = vault.features.firstIndex(where: { $0.id == id }) else {
            throw StorageError.notFound
        }
        guard vault.projects.contains(where: { $0.id == projectId }) else {
            throw StorageError.notFound
        }
        vault.features[index].projectId = projectId
        vault.features[index].updatedAt = .now
        let updated = vault.features[index]
        try writeVaultData(vault)
        return updated
    }

    // Deletes feature; entries in it become unorganized (featureId = nil)
    func deleteFeature(id: UUID) throws {
        var vault = try loadAll()
        vault.features.removeAll { $0.id == id }
        for i in vault.entries.indices where vault.entries[i].featureId == id {
            vault.entries[i].featureId = nil
        }
        try writeVaultData(vault)
        logger.info("Deleted feature \(id); orphaned entries set to unorganized")
    }

    // MARK: - Export / Import

    func exportVault() throws -> Data {
        try encode(try loadAll())
    }

    @discardableResult
    func importVault(from data: Data) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // Accept both v2 VaultData and legacy [Entry]
        let imported: VaultData
        if let v2 = try? decoder.decode(VaultData.self, from: data) {
            imported = v2
        } else {
            do {
                let entries = try decoder.decode([Entry].self, from: data)
                imported = VaultData(entries: entries)
            } catch let e as DecodingError {
                throw StorageError.decodeFailed(e)
            }
        }

        var existing = try loadAll()

        let existingProjectIDs = Set(existing.projects.map(\.id))
        let newProjects = imported.projects.filter { !existingProjectIDs.contains($0.id) }
        existing.projects.append(contentsOf: newProjects)

        let existingFeatureIDs = Set(existing.features.map(\.id))
        let newFeatures = imported.features.filter { !existingFeatureIDs.contains($0.id) }
        existing.features.append(contentsOf: newFeatures)

        let existingEntryIDs = Set(existing.entries.map(\.id))
        let newEntries = imported.entries.filter { !existingEntryIDs.contains($0.id) }
        existing.entries.append(contentsOf: newEntries)
        existing.entries.sort { $0.updatedAt > $1.updatedAt }

        try writeVaultData(existing)
        logger.info("Imported: \(newProjects.count) projects, \(newFeatures.count) features, \(newEntries.count) entries")
        return newEntries.count
    }

    // MARK: - Private

    private func writeVaultData(_ vault: VaultData) throws {
        let data = try encode(vault)
        let tempURL = vaultURL.appendingPathExtension("tmp")
        do {
            try data.write(to: tempURL, options: .atomic)
        } catch {
            throw StorageError.writeFailed(error)
        }
        do {
            _ = try fileManager.replaceItemAt(vaultURL, withItemAt: tempURL)
        } catch {
            do {
                try fileManager.moveItem(at: tempURL, to: vaultURL)
            } catch let moveError {
                try? fileManager.removeItem(at: tempURL)
                throw StorageError.writeFailed(moveError)
            }
        }
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            return try encoder.encode(value)
        } catch {
            throw StorageError.encodeFailed(error)
        }
    }
}
