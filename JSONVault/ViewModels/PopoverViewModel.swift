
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
    var saveConfirmed = false

    var isCleaning: Bool = false

    /// Current parsed document (nil while invalid).
    var document: JSONDocument? = nil
    /// Last valid document, kept dimmed while the user is mid-edit.
    var lastValidDocument: JSONDocument? = nil

    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "PopoverViewModel")
    private var debounceTask: Task<Void, Never>?
    private let storage: VaultStorage? = {
        do {
            return try VaultStorage()
        } catch {
            NSLog("[JSONVault] PopoverViewModel storage init FAILED: %@", String(describing: error))
            return nil
        }
    }()

    // MARK: - Cleaning

    private func scheduleClean() {
        debounceTask?.cancel()
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            status = .waiting
            cleanedJSON = ""
            document = nil
            lastValidDocument = nil
            isCleaning = false
            return
        }
        isCleaning = true
        let input = rawInput
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) { JSONCleaner.clean(input) }.value
            guard !Task.isCancelled, let self else { return }
            self.apply(result)
            self.isCleaning = false
        }
    }

    private func apply(_ result: CleanResult) {
        if result.ok, let value = result.value {
            cleanedJSON = result.cleaned
            status = result.transforms.isEmpty ? .valid : .cleaned(result.transforms)
            let doc = JSONDocument(value)
            document = doc
            lastValidDocument = doc
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                title = autoTitle(from: value)
            }
        } else {
            cleanedJSON = ""
            document = nil
            status = .invalid(result.error ?? String(localized: "Invalid JSON", comment: "Error status"))
        }
    }

    private func autoTitle(from value: JSONValue) -> String {
        switch value {
        case .object(let members):
            for candidate in ["name", "title", "type", "event", "action", "kind"] {
                if case .string(let s) = value[candidate], !s.isEmpty {
                    return s
                }
            }
            if let first = members.first?.key {
                return first.prefix(1).uppercased() + first.dropFirst()
            }
            return "Object"
        case .array(let a):
            return "Array · \(a.count) item\(a.count == 1 ? "" : "s")"
        default:
            return "JSON"
        }
    }

    // MARK: - Actions

    func clear() {
        debounceTask?.cancel()
        rawInput = ""
        title = ""
        cleanedJSON = ""
        document = nil
        lastValidDocument = nil
        status = .waiting
        isCleaning = false
    }

    func copyClean() {
        guard !cleanedJSON.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cleanedJSON, forType: .string)
    }

    func save() async {
        NSLog("[JSONVault] PopoverViewModel.save() entry")
        guard !cleanedJSON.isEmpty, document != nil else {
            NSLog("[JSONVault] save aborted — no valid JSON")
            return
        }
        guard let storage else {
            NSLog("[JSONVault] save aborted — storage is nil")
            return
        }
        let entryTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = Entry(
            title: entryTitle.isEmpty ? String(localized: "Untitled JSON", comment: "Default entry title") : entryTitle,
            cleaned: cleanedJSON
        )
        do {
            try await storage.saveEntry(entry)
            NSLog("[JSONVault] save() committed entry id=%@", entry.id.uuidString)
            
            
            NotificationCenter.default.post(name: .vaultEntrySaved, object: nil)
            saveConfirmed = true
            try? await Task.sleep(for: .milliseconds(1500))
            saveConfirmed = false
        } catch {
            NSLog("[JSONVault] save() FAILED: %@", String(describing: error))
            logger.error("Save failed: \(error)")
        }
    }

    func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        // Setting rawInput schedules a debounced, off-main clean.
        rawInput = text
    }
}
