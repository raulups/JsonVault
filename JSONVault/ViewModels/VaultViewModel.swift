// VaultViewModel — drives the vault window: entry list, selection, search, compare, diff
import Foundation
import AppKit
import Observation
import os.log

@MainActor
@Observable
final class VaultViewModel {

    // MARK: - State

    private(set) var entries: [Entry] = []
    private(set) var filteredEntries: [Entry] = []
    /// True while `loadEntries()` is in flight — drives the sidebar skeleton loader.
    private(set) var isLoading: Bool = true

    var selectedEntryA: Entry?
    var selectedEntryB: Entry?
    var searchQuery: String = "" { didSet { updateFiltered() } }
    var compareMode: Bool = false
    var rawModeA: Bool = false
    var rawModeB: Bool = false
    private(set) var diffResult: DiffResult?

    // MARK: - Private

    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "VaultViewModel")
    private let storage: VaultStorage?
    private let sessionKey = "jsonvault.session.v1"

    // MARK: - Init

    init(storage: VaultStorage? = try? VaultStorage()) {
        self.storage = storage
    }

    // MARK: - Load

    func loadEntries() async {
        isLoading = true
        defer { isLoading = false }
        // Give the skeleton loader a beat to render even on fast loads
        try? await Task.sleep(for: .milliseconds(180))
        do {
            entries = try await storage?.loadEntries() ?? []
            updateFiltered()
            restoreSession()
        } catch {
            logger.error("loadEntries failed: \(error)")
        }
    }

    // MARK: - Selection

    func selectEntryA(_ entry: Entry) {
        selectedEntryA = entry
        recomputeDiff()
        persistSession()
    }

    func selectEntryB(_ entry: Entry) {
        selectedEntryB = entry
        compareMode = true
        recomputeDiff()
        persistSession()
    }

    func toggleCompare() {
        compareMode.toggle()
        if !compareMode {
            selectedEntryB = nil
            diffResult = nil
        }
        persistSession()
    }

    // MARK: - CRUD

    func deleteEntry(_ entry: Entry) async {
        do {
            try await storage?.deleteEntry(id: entry.id)
            entries.removeAll { $0.id == entry.id }
            if selectedEntryA?.id == entry.id { selectedEntryA = nil }
            if selectedEntryB?.id == entry.id { selectedEntryB = nil }
            updateFiltered()
            recomputeDiff()
            persistSession()
        } catch {
            logger.error("deleteEntry failed: \(error)")
        }
    }

    func toggleStar(_ entry: Entry) async {
        do {
            guard let updated = try await storage?.updateEntry(id: entry.id, starred: !entry.starred) else { return }
            replaceEntry(updated)
            if selectedEntryA?.id == updated.id { selectedEntryA = updated }
            if selectedEntryB?.id == updated.id { selectedEntryB = updated }
        } catch {
            logger.error("toggleStar failed: \(error)")
        }
    }

    func renameEntry(_ entry: Entry, title: String) async {
        do {
            guard let updated = try await storage?.updateEntry(id: entry.id, title: title) else { return }
            replaceEntry(updated)
            if selectedEntryA?.id == updated.id { selectedEntryA = updated }
            if selectedEntryB?.id == updated.id { selectedEntryB = updated }
        } catch {
            logger.error("renameEntry failed: \(error)")
        }
    }

    func duplicateEntry(_ entry: Entry) async {
        let copy = Entry(
            title: entry.title + String(localized: " (copy)", comment: "Duplicate entry title suffix"),
            cleaned: entry.cleaned,
            rawValue: entry.rawValue
        )
        do {
            try await storage?.saveEntry(copy)
            entries.insert(copy, at: 0)
            updateFiltered()
        } catch {
            logger.error("duplicateEntry failed: \(error)")
        }
    }

    // MARK: - Export / Import

    func exportVault() async {
        guard let storage else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "vault-export.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try await storage.exportVault()
            try data.write(to: url, options: .atomic)
            logger.info("Vault exported to \(url.path)")
        } catch {
            logger.error("exportVault failed: \(error)")
        }
    }

    func importVault() async {
        guard let storage else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let count = try await storage.importVault(from: data)
            logger.info("Imported \(count) entries")
            await loadEntries()
        } catch {
            logger.error("importVault failed: \(error)")
        }
    }

    // MARK: - Helpers

    private func updateFiltered() {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = q.isEmpty ? entries : entries.filter { $0.title.lowercased().contains(q) }
        filteredEntries = base.sorted {
            if $0.starred != $1.starred { return $0.starred }
            return $0.updatedAt > $1.updatedAt
        }
    }

    private func replaceEntry(_ updated: Entry) {
        guard let idx = entries.firstIndex(where: { $0.id == updated.id }) else { return }
        entries[idx] = updated
        updateFiltered()
    }

    private func recomputeDiff() {
        guard compareMode, let a = selectedEntryA, let b = selectedEntryB else {
            diffResult = nil
            return
        }
        diffResult = JSONDiffer.diff(a.rawValue, b.rawValue)
    }

    // MARK: - Session persistence

    private func persistSession() {
        var dict: [String: String] = [:]
        if let a = selectedEntryA { dict["a"] = a.id.uuidString }
        if let b = selectedEntryB { dict["b"] = b.id.uuidString }
        dict["compare"] = compareMode ? "1" : "0"
        UserDefaults.standard.set(dict, forKey: sessionKey)
    }

    private func restoreSession() {
        guard let dict = UserDefaults.standard.dictionary(forKey: sessionKey) as? [String: String] else { return }
        if let idStr = dict["a"], let id = UUID(uuidString: idStr) {
            selectedEntryA = entries.first { $0.id == id }
        }
        if let idStr = dict["b"], let id = UUID(uuidString: idStr) {
            selectedEntryB = entries.first { $0.id == id }
        }
        compareMode = dict["compare"] == "1"
        recomputeDiff()
    }
}
