

import Foundation
import AppKit
import SwiftUI
import Observation
import os.log

@MainActor
@Observable
final class NewEntryPanelViewModel {

    enum StatusKind: Equatable { case waiting, ok, error }

    // MARK: - User input

    var title: String = ""
    var jsonInput: String = "" { didSet { processInput() } }

    // MARK: - Derived state

    private(set) var statusKind: StatusKind = .waiting
    private(set) var statusMessage: String = ""
    private(set) var document: JSONDocument?
    private(set) var sizeBadge: String = ""
    private(set) var cleanedJSON: String = ""

    var statusColor: Color {
        switch statusKind {
        case .waiting: return Color.vaultTextFaint
        case .ok:      return Color.vaultGreen
        case .error:   return Color.vaultRed
        }
    }

    // MARK: - Private

    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "NewEntryPanelViewModel")
    private var debounceTask: Task<Void, Never>?

    // MARK: - Input pipeline

    func processInput() {
        debounceTask?.cancel()
        let trimmed = jsonInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusKind = .waiting
            statusMessage = String(localized: "Waiting", comment: "Panel status — empty input")
            document = nil
            sizeBadge = ""
            cleanedJSON = ""
            return
        }
        let input = jsonInput
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) { JSONCleaner.clean(input) }.value
            guard !Task.isCancelled, let self else { return }
            self.apply(result)
        }
    }

    private func apply(_ result: CleanResult) {
        if result.ok, let value = result.value {
            cleanedJSON = result.cleaned
            document = JSONDocument(value)
            sizeBadge = sizeLabel(result.cleaned.utf8.count)
            statusKind = .ok
            if result.transforms.isEmpty {
                statusMessage = String(localized: "Valid JSON", comment: "Panel status — direct parse")
            } else {
                let n = result.transforms.count
                statusMessage = String(
                    format: String(localized: "Cleaned (%d transforms)",
                                   comment: "Panel status — cleaner applied N transforms"),
                    n
                )
            }
        } else {
            statusKind = .error
            statusMessage = result.error
                ?? String(localized: "Invalid JSON", comment: "Panel status — parse failed")
            document = nil
            sizeBadge = ""
            cleanedJSON = ""
        }
    }

    // MARK: - Actions

    func buildEntry(featureId: UUID? = nil) async -> Entry? {
        guard statusKind == .ok, document != nil, !cleanedJSON.isEmpty else { return nil }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmedTitle.isEmpty
            ? String(localized: "Untitled JSON", comment: "Default New Entry title")
            : trimmedTitle
        return Entry(title: finalTitle, cleaned: cleanedJSON, featureId: featureId)
    }

    func copyToClipboard() {
        guard !cleanedJSON.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cleanedJSON, forType: .string)
    }

    func clear() {
        debounceTask?.cancel()
        title = ""
        jsonInput = ""
        statusKind = .waiting
        statusMessage = ""
        document = nil
        sizeBadge = ""
        cleanedJSON = ""
    }

    // MARK: - Helpers

    private func sizeLabel(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
        return String(format: "%.1f MB", Double(bytes) / (1024 * 1024))
    }
}
