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

    /// True only when compareMode is on AND pane B actually has an entry. Use
    /// this everywhere instead of `compareMode` when rendering / gating pane B
    /// — it prevents stale state from showing an empty pane B after restore or
    /// a half-completed toggle.
    var hasPaneB: Bool { selectedEntryB != nil && compareMode }

    // Cached JSON trees — built off the main actor so selection feels instant
    // even for huge payloads.
    private(set) var cachedTreeA: JSONNode?
    private(set) var cachedTreeB: JSONNode?
    private(set) var isParsingA: Bool = false
    private(set) var isParsingB: Bool = false

    // MARK: - Private

    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "VaultViewModel")
    private let storage: VaultStorage?
    private let sessionKey = "jsonvault.session.v1"
    private var parseTaskA: Task<Void, Never>?
    private var parseTaskB: Task<Void, Never>?
    @ObservationIgnored private var savedObserver: NSObjectProtocol?

    // MARK: - Init

    init(storage: VaultStorage? = try? VaultStorage()) {
        self.storage = storage
        // Reload whenever a save lands on disk (popover Save, paste-and-save,
        // duplicate, import). Keeps the sidebar in sync without manual refresh.
        savedObserver = NotificationCenter.default.addObserver(
            forName: .vaultEntrySaved,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refreshEntries() }
        }
    }

    deinit {
        if let obs = savedObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    /// Reload entries from disk without disturbing the current selection.
    func refreshEntries() async {
        do {
            entries = try await storage?.loadEntries() ?? []
            updateFiltered()
        } catch {
            logger.error("refreshEntries failed: \(error)")
        }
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
        // Reset stale state FIRST so SwiftUI's next render pass shows the
        // skeleton immediately with the new entry's header. If we set the
        // entry first, the pane briefly renders the OLD cached tree under the
        // NEW entry which is jarring and forces SwiftUI to lay out twice.
        parseTaskA?.cancel()
        cachedTreeA = nil
        isParsingA = true
        selectedEntryA = entry
        scheduleParseA(for: entry)
        // Diff + session persist are non-visual, run them after the visual
        // state is already committed.
        recomputeDiff()
        persistSession()
    }

    func selectEntryB(_ entry: Entry) {
        parseTaskB?.cancel()
        cachedTreeB = nil
        isParsingB = true
        selectedEntryB = entry
        compareMode = true
        scheduleParseB(for: entry)
        recomputeDiff()
        persistSession()
    }

    func toggleCompare() {
        compareMode.toggle()
        if !compareMode {
            selectedEntryB = nil
            cachedTreeB = nil
            isParsingB = false
            parseTaskB?.cancel()
            diffResult = nil
        }
        persistSession()
    }

    // MARK: - Pane close (clear without deleting the entry)

    /// Closes pane A. Per spec: must NOT touch compareMode.
    func closePaneA() {
        selectedEntryA = nil
        cachedTreeA = nil
        isParsingA = false
        parseTaskA?.cancel()
        // diffResult is recomputed — it will end up nil since A is gone.
        recomputeDiff()
        persistSession()
    }

    /// Closes pane B. Per spec: must also disable compareMode.
    func closePaneB() {
        selectedEntryB = nil
        cachedTreeB = nil
        isParsingB = false
        parseTaskB?.cancel()
        compareMode = false
        diffResult = nil
        persistSession()
    }

    // MARK: - Async tree parsing

    // Note: callers (selectEntryA/B, restoreSession) handle the "clear + set
    // loading" prelude themselves so the UI reflects the loading state in the
    // same render pass that switches the entry. These methods only kick off
    // the background build.

    private func scheduleParseA(for entry: Entry) {
        let entryID = entry.id
        let value = entry.rawValue
        parseTaskA = Task { [weak self] in
            let root = await Task.detached(priority: .userInitiated) {
                JSONTreeBuilder.build(value: value)
            }.value
            guard let self, !Task.isCancelled else { return }
            if self.selectedEntryA?.id == entryID {
                self.cachedTreeA = root
                self.isParsingA = false
            }
        }
    }

    private func scheduleParseB(for entry: Entry) {
        let entryID = entry.id
        let value = entry.rawValue
        parseTaskB = Task { [weak self] in
            let root = await Task.detached(priority: .userInitiated) {
                JSONTreeBuilder.build(value: value)
            }.value
            guard let self, !Task.isCancelled else { return }
            if self.selectedEntryB?.id == entryID {
                self.cachedTreeB = root
                self.isParsingB = false
            }
        }
    }

    // MARK: - CRUD

    func deleteEntry(_ entry: Entry) async {
        do {
            try await storage?.deleteEntry(id: entry.id)
            entries.removeAll { $0.id == entry.id }
            if selectedEntryA?.id == entry.id {
                selectedEntryA = nil
                cachedTreeA = nil
                isParsingA = false
                parseTaskA?.cancel()
            }
            if selectedEntryB?.id == entry.id {
                selectedEntryB = nil
                cachedTreeB = nil
                isParsingB = false
                parseTaskB?.cancel()
            }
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
        if let idStr = dict["a"], let id = UUID(uuidString: idStr),
           let entry = entries.first(where: { $0.id == id }) {
            isParsingA = true
            selectedEntryA = entry
            scheduleParseA(for: entry)
        }
        if let idStr = dict["b"], let id = UUID(uuidString: idStr),
           let entry = entries.first(where: { $0.id == id }) {
            isParsingB = true
            selectedEntryB = entry
            scheduleParseB(for: entry)
        }
        // Safeguard: compareMode can only be true if B was actually restored.
        // Prevents an orphan compareMode=true with selectedEntryB=nil (which
        // would later auto-enable compare the moment any pane is touched).
        compareMode = (dict["compare"] == "1") && (selectedEntryB != nil)
        recomputeDiff()
    }
}
