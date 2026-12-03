
import Foundation
import AppKit
import Observation
import os.log

@MainActor
@Observable
final class VaultViewModel {

    // MARK: - Hierarchy state

    private(set) var projects: [Project] = []
    private(set) var features: [Feature] = []
    private(set) var entries: [Entry] = []

    var selectedProject: Project? = nil {
        didSet {
            if selectedProject?.id != oldValue?.id {
                selectedFeature = nil
            }
        }
    }
    var selectedFeature: Feature? = nil

    // MARK: - Pane state

    var selectedEntryA: Entry?
    var selectedEntryB: Entry?
    var searchQuery: String = "" { didSet { updateFiltered() } }
    var compareMode: Bool = false
    var rawModeA: Bool = false
    var rawModeB: Bool = false
    private(set) var diffResult: DiffResult?
    /// Change currently focused by the diff bar's previous/next navigation.
    private(set) var diffFocus: DiffFocus?

    struct DiffFocus: Equatable {
        let index: Int
        let change: DiffChange
        let id = UUID()
    }

    private(set) var isLoading: Bool = true

    var sidebarVisible: Bool = true {
        didSet { UserDefaults.standard.set(sidebarVisible, forKey: Self.sidebarVisibleKey) }
    }
    private static let sidebarVisibleKey = "jsonvault.sidebarVisible"

    var showingNewEntryPanel: Bool = false

    var hasPaneB: Bool { selectedEntryB != nil && compareMode }

    private(set) var documentA: JSONDocument?
    private(set) var documentB: JSONDocument?
    private(set) var isParsingA: Bool = false
    private(set) var isParsingB: Bool = false

    // MARK: - Filtered / computed

    private(set) var filteredEntries: [Entry] = []

    var featuresForSelectedProject: [Feature] {
        guard let p = selectedProject else { return [] }
        return features.filter { $0.projectId == p.id }
    }

    var entriesForSelectedFeature: [Entry] {
        guard let f = selectedFeature else { return [] }
        return entries
            .filter { $0.featureId == f.id }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var unorganizedEntries: [Entry] {
        entries
            .filter { $0.featureId == nil }
            .sorted {
                if $0.starred != $1.starred { return $0.starred }
                return $0.updatedAt > $1.updatedAt
            }
    }

    func features(for project: Project) -> [Feature] {
        features.filter { $0.projectId == project.id }
    }

    func entries(for feature: Feature) -> [Entry] {
        entries
            .filter { $0.featureId == feature.id }
            .sorted {
                if $0.starred != $1.starred { return $0.starred }
                return $0.updatedAt > $1.updatedAt
            }
    }

    // MARK: - Private

    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "VaultViewModel")
    private let storage: VaultStorage?
    private let sessionKey = "jsonvault.session.v2"
    private var parseTaskA: Task<Void, Never>?
    private var parseTaskB: Task<Void, Never>?
    private var diffTask: Task<Void, Never>?
    @ObservationIgnored private var savedObserver: NSObjectProtocol?

    // MARK: - Init

    init(storage: VaultStorage? = try? VaultStorage()) {
        self.storage = storage
        if let stored = UserDefaults.standard.object(forKey: Self.sidebarVisibleKey) as? Bool {
            self.sidebarVisible = stored
        }
        savedObserver = NotificationCenter.default.addObserver(
            forName: .vaultEntrySaved,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refreshAll() }
        }
    }

    deinit {
        if let obs = savedObserver { NotificationCenter.default.removeObserver(obs) }
    }

    // MARK: - Load

    func loadEntries() async {
        isLoading = true
        defer { isLoading = false }
        try? await Task.sleep(for: .milliseconds(180))
        do {
            let vault = try await storage?.loadAll() ?? VaultData()
            applyVaultData(vault)
            restoreSession()
        } catch {
            logger.error("loadEntries failed: \(error)")
        }
    }

    func refreshAll() async {
        do {
            let vault = try await storage?.loadAll() ?? VaultData()
            applyVaultData(vault)
        } catch {
            logger.error("refreshAll failed: \(error)")
        }
    }

    private func applyVaultData(_ vault: VaultData) {
        projects = vault.projects.sorted { $0.name < $1.name }
        features = vault.features.sorted { $0.name < $1.name }
        entries  = vault.entries
        updateFiltered()
    }

    // MARK: - Selection

    func selectEntryA(_ entry: Entry) {
        selectedEntryA = entry
        scheduleParse(for: entry, pane: .a)
        persistSession()
    }

    func selectEntryB(_ entry: Entry) {
        selectedEntryB = entry
        compareMode = true
        scheduleParse(for: entry, pane: .b)
        persistSession()
    }

    func toggleCompare() {
        compareMode.toggle()
        if !compareMode {
            clearPaneB()
        }
        persistSession()
    }

    // MARK: - Pane close (clear without deleting the entry)

    func closePaneA() {
        parseTaskA?.cancel()
        selectedEntryA = nil
        documentA = nil
        isParsingA = false
        recomputeDiff()
        persistSession()
    }

    func closePaneB() {
        clearPaneB()
        compareMode = false
        persistSession()
    }

    private func clearPaneB() {
        parseTaskB?.cancel()
        selectedEntryB = nil
        documentB = nil
        isParsingB = false
        recomputeDiff()
    }

    // MARK: - Diff navigation

    func focusNextDiff() { moveDiffFocus(by: 1) }
    func focusPreviousDiff() { moveDiffFocus(by: -1) }

    private func moveDiffFocus(by step: Int) {
        guard let changes = diffResult?.changes, !changes.isEmpty else { return }
        let next: Int
        if let current = diffFocus?.index {
            next = (current + step + changes.count) % changes.count
        } else {
            next = step > 0 ? 0 : changes.count - 1
        }
        diffFocus = DiffFocus(index: next, change: changes[next])
    }

    // MARK: - Async parsing

    private func scheduleParse(for entry: Entry, pane: PaneRole) {
        let entryID = entry.id
        let text = entry.cleaned
        switch pane {
        case .a: parseTaskA?.cancel(); documentA = nil; isParsingA = true
        case .b: parseTaskB?.cancel(); documentB = nil; isParsingB = true
        }
        recomputeDiff()

        let task = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { () -> Result<JSONValue, JSONParseError> in
                do { return .success(try JSONParser.parse(text)) }
                catch let error as JSONParseError { return .failure(error) }
                catch { return .failure(JSONParseError(message: "\(error)", offset: 0, line: 1, column: 1)) }
            }.value
            guard let self, !Task.isCancelled else { return }
            let document: JSONDocument?
            switch result {
            case .success(let value):
                document = JSONDocument(value)
            case .failure(let error):
                self.logger.error("Entry \(entryID) could not be parsed: \(error.localizedDescription)")
                document = nil
            }
            switch pane {
            case .a:
                guard self.selectedEntryA?.id == entryID else { return }
                self.documentA = document
                self.isParsingA = false
            case .b:
                guard self.selectedEntryB?.id == entryID else { return }
                self.documentB = document
                self.isParsingB = false
            }
            self.recomputeDiff()
        }
        switch pane {
        case .a: parseTaskA = task
        case .b: parseTaskB = task
        }
    }

    // MARK: - Entry CRUD

    func saveNewEntry(_ entry: Entry) async {
        guard let storage else { return }
        do {
            try await storage.saveEntry(entry)
            selectEntryA(entry)
            NotificationCenter.default.post(name: .vaultEntrySaved, object: nil)
        } catch {
            logger.error("saveNewEntry failed: \(error)")
        }
    }

    func deleteEntry(_ entry: Entry) async {
        do {
            try await storage?.deleteEntry(id: entry.id)
            entries.removeAll { $0.id == entry.id }
            if selectedEntryA?.id == entry.id {
                parseTaskA?.cancel()
                selectedEntryA = nil
                documentA = nil
                isParsingA = false
            }
            if selectedEntryB?.id == entry.id {
                clearPaneB()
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
            featureId: entry.featureId
        )
        do {
            try await storage?.saveEntry(copy)
            entries.insert(copy, at: 0)
            updateFiltered()
        } catch {
            logger.error("duplicateEntry failed: \(error)")
        }
    }

    func moveEntry(_ entry: Entry, toFeature featureId: UUID?) async {
        do {
            guard let updated = try await storage?.moveEntry(id: entry.id, toFeature: featureId) else { return }
            replaceEntry(updated)
        } catch {
            logger.error("moveEntry failed: \(error)")
        }
    }

    // MARK: - Project CRUD

    func createProject(name: String) async {
        do {
            guard let project = try await storage?.createProject(name: name) else { return }
            projects.append(project)
            projects.sort { $0.name < $1.name }
        } catch {
            logger.error("createProject failed: \(error)")
        }
    }

    func renameProject(_ project: Project, name: String) async {
        do {
            guard let updated = try await storage?.updateProject(id: project.id, name: name) else { return }
            guard let idx = projects.firstIndex(where: { $0.id == updated.id }) else { return }
            projects[idx] = updated
            projects.sort { $0.name < $1.name }
            if selectedProject?.id == updated.id { selectedProject = updated }
        } catch {
            logger.error("renameProject failed: \(error)")
        }
    }

    func recolorProject(_ project: Project, color: FolderColor) async {
        do {
            guard let updated = try await storage?.updateProject(id: project.id, color: color) else { return }
            guard let idx = projects.firstIndex(where: { $0.id == updated.id }) else { return }
            projects[idx] = updated
            if selectedProject?.id == updated.id { selectedProject = updated }
        } catch {
            logger.error("recolorProject failed: \(error)")
        }
    }

    func deleteProject(_ project: Project) async {
        do {
            try await storage?.deleteProject(id: project.id)
            let deletedFeatureIds = Set(features.filter { $0.projectId == project.id }.map(\.id))
            projects.removeAll { $0.id == project.id }
            features.removeAll { $0.projectId == project.id }
            for i in entries.indices where deletedFeatureIds.contains(entries[i].featureId ?? UUID()) {
                entries[i].featureId = nil
            }
            if selectedProject?.id == project.id { selectedProject = nil }
            updateFiltered()
        } catch {
            logger.error("deleteProject failed: \(error)")
        }
    }

    // MARK: - Feature CRUD

    func createFeature(name: String, inProject project: Project) async {
        do {
            guard let feature = try await storage?.createFeature(name: name, projectId: project.id) else { return }
            features.append(feature)
            features.sort { $0.name < $1.name }
        } catch {
            logger.error("createFeature failed: \(error)")
        }
    }

    func renameFeature(_ feature: Feature, name: String) async {
        do {
            guard let updated = try await storage?.updateFeature(id: feature.id, name: name) else { return }
            guard let idx = features.firstIndex(where: { $0.id == updated.id }) else { return }
            features[idx] = updated
            features.sort { $0.name < $1.name }
            if selectedFeature?.id == updated.id { selectedFeature = updated }
        } catch {
            logger.error("renameFeature failed: \(error)")
        }
    }

    func recolorFeature(_ feature: Feature, color: FolderColor) async {
        do {
            guard let updated = try await storage?.updateFeature(id: feature.id, color: color) else { return }
            guard let idx = features.firstIndex(where: { $0.id == updated.id }) else { return }
            features[idx] = updated
            if selectedFeature?.id == updated.id { selectedFeature = updated }
        } catch {
            logger.error("recolorFeature failed: \(error)")
        }
    }

    func deleteFeature(_ feature: Feature) async {
        do {
            try await storage?.deleteFeature(id: feature.id)
            features.removeAll { $0.id == feature.id }
            for i in entries.indices where entries[i].featureId == feature.id {
                entries[i].featureId = nil
            }
            if selectedFeature?.id == feature.id { selectedFeature = nil }
            updateFiltered()
        } catch {
            logger.error("deleteFeature failed: \(error)")
        }
    }

    func moveFeature(_ feature: Feature, toProject project: Project) async {
        do {
            guard let updated = try await storage?.moveFeature(id: feature.id, toProject: project.id) else { return }
            guard let idx = features.firstIndex(where: { $0.id == updated.id }) else { return }
            features[idx] = updated
        } catch {
            logger.error("moveFeature failed: \(error)")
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

    /// Diffs off the main thread once both documents are parsed.
    private func recomputeDiff() {
        diffTask?.cancel()
        diffFocus = nil
        guard compareMode, let a = documentA, let b = documentB else {
            diffResult = nil
            return
        }
        diffTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                JSONDiffer.diff(a.value, b.value)
            }.value
            guard let self, !Task.isCancelled,
                  self.documentA === a, self.documentB === b else { return }
            self.diffResult = result
        }
    }

    // MARK: - Session persistence

    private func persistSession() {
        var dict: [String: String] = [:]
        if let a = selectedEntryA   { dict["a"]       = a.id.uuidString }
        if let b = selectedEntryB   { dict["b"]       = b.id.uuidString }
        if let p = selectedProject  { dict["project"] = p.id.uuidString }
        if let f = selectedFeature  { dict["feature"] = f.id.uuidString }
        dict["compare"] = compareMode ? "1" : "0"
        UserDefaults.standard.set(dict, forKey: sessionKey)
    }

    private func restoreSession() {
        guard let dict = UserDefaults.standard.dictionary(forKey: sessionKey) as? [String: String] else { return }
        compareMode = dict["compare"] == "1"
        if let idStr = dict["project"], let id = UUID(uuidString: idStr) {
            selectedProject = projects.first { $0.id == id }
        }
        if let idStr = dict["feature"], let id = UUID(uuidString: idStr) {
            selectedFeature = features.first { $0.id == id }
        }
        if let idStr = dict["a"], let id = UUID(uuidString: idStr),
           let entry = entries.first(where: { $0.id == id }) {
            selectedEntryA = entry
            scheduleParse(for: entry, pane: .a)
        }
        if compareMode, let idStr = dict["b"], let id = UUID(uuidString: idStr),
           let entry = entries.first(where: { $0.id == id }) {
            selectedEntryB = entry
            scheduleParse(for: entry, pane: .b)
        }
        compareMode = compareMode && selectedEntryB != nil
        recomputeDiff()
    }
}
