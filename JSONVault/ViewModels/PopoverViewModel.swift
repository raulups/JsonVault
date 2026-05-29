// PopoverViewModel — drives the popover UI: cleaning, status, tree, save
import Foundation
import AppKit
import Observation
import os.log

@MainActor
@Observable
final class PopoverViewModel {
    enum Status: Equatable {
        case waiting
        case valid
        case cleaned([String])
        case invalid(String)
    }

    var rawInput: String = "" { didSet { scheduleClean() } }
    var title: String = ""
    var status: Status = .waiting
    var cleanedJSON: String = ""
    var parsedValue: JSONValue? = nil
    var saveConfirmed = false

    // True while the 180ms debounce timer is in flight — drives the preview
    // skeleton loader.
    var isCleaning: Bool = false

    // Tree state
    var treeRoot: JSONNode? = nil
    var expandedPaths: Set<String> = []

    /// Kept across invalid edits so the preview can fall back to the last
    /// valid parse (rendered at opacity 0.5 with a "Last valid" badge).
    var lastValidTreeRoot: JSONNode? = nil

    var visibleTreeNodes: [JSONNode] {
        guard let root = treeRoot else { return [] }
        return JSONTreeBuilder.visibleNodes(roots: [root], expanded: expandedPaths)
    }

    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "PopoverViewModel")
    private var debounceTask: Task<Void, Never>?
    private let storage: VaultStorage? = try? VaultStorage()
    @ObservationIgnored private var autoPasteObserver: NSObjectProtocol?

    init() {
        // Listen for the global ⌘⇧L (or alt combo) auto-paste hotkey. We can
        // be created before the popover is actually shown, so we install the
        // observer at init time and tear it down in deinit.
        autoPasteObserver = NotificationCenter.default.addObserver(
            forName: .popoverAutoPasteRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pasteFromClipboard() }
        }
    }

    deinit {
        // autoPasteObserver is @ObservationIgnored and treated as nonisolated
        // by the compiler; safe to read directly in deinit.
        if let obs = autoPasteObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Cleaning

    private func scheduleClean() {
        debounceTask?.cancel()
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            status = .waiting
            cleanedJSON = ""
            parsedValue = nil
            treeRoot = nil
            lastValidTreeRoot = nil
            expandedPaths = []
            isCleaning = false
            return
        }
        isCleaning = true
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self else { return }
            self.runClean()
            self.isCleaning = false
        }
    }

    private func runClean() {
        let result = JSONCleaner.clean(rawInput)
        if result.ok, let any = result.value {
            cleanedJSON = result.cleaned
            let value = JSONValue.from(any: any)
            parsedValue = value
            status = result.transforms.isEmpty ? .valid : .cleaned(result.transforms)
            buildTree(from: value)
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                title = autoTitle(from: value)
            }
        } else {
            cleanedJSON = ""
            parsedValue = nil
            treeRoot = nil
            expandedPaths = []
            status = .invalid(result.error ?? String(localized: "Invalid JSON", comment: "Error status"))
        }
    }

    private func autoTitle(from value: JSONValue) -> String {
        switch value {
        case .object(let d):
            for candidate in ["name", "title", "type", "event", "action", "kind"] {
                if let v = d[candidate], case .string(let s) = v, !s.isEmpty {
                    return s
                }
            }
            if let first = d.keys.sorted().first {
                return first.prefix(1).uppercased() + first.dropFirst()
            }
            return "Object"
        case .array(let a):
            return "Array · \(a.count) item\(a.count == 1 ? "" : "s")"
        default:
            return "JSON"
        }
    }

    private func buildTree(from value: JSONValue) {
        let root = JSONTreeBuilder.build(value: value)
        treeRoot = root
        lastValidTreeRoot = root
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    // MARK: - Tree Interaction

    func toggleNode(path: String) {
        if expandedPaths.contains(path) {
            expandedPaths.remove(path)
        } else {
            expandedPaths.insert(path)
        }
    }

    func expandAll() {
        guard let root = treeRoot else { return }
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    func collapseAll() {
        expandedPaths = []
    }

    // MARK: - Actions

    func clear() {
        debounceTask?.cancel()
        rawInput = ""
        title = ""
        cleanedJSON = ""
        parsedValue = nil
        treeRoot = nil
        lastValidTreeRoot = nil
        expandedPaths = []
        status = .waiting
        isCleaning = false
    }

    func copyClean() {
        guard !cleanedJSON.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cleanedJSON, forType: .string)
    }

    func save() async {
        guard !cleanedJSON.isEmpty, let value = parsedValue else { return }
        let entryTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = Entry(
            title: entryTitle.isEmpty ? String(localized: "Untitled", comment: "Default entry title") : entryTitle,
            cleaned: cleanedJSON,
            rawValue: value
        )
        do {
            try await storage?.saveEntry(entry)
            logger.info("Saved entry: \(entry.title)")
            saveConfirmed = true
            try? await Task.sleep(for: .milliseconds(1500))
            saveConfirmed = false
        } catch {
            logger.error("Save failed: \(error)")
        }
    }

    func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        rawInput = text
        // Force the cleaner to run immediately rather than wait the 180ms
        // debounce — the user explicitly invoked auto-paste from outside.
        debounceTask?.cancel()
        runClean()
        isCleaning = false
    }
}
