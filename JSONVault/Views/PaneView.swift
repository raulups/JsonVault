// PaneView — content pane: header, search, JSON tree or raw text, drop zone
import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct PaneView: View {
    let entry: Entry?
    let rawMode: Bool
    let onRawModeToggle: () -> Void
    let onDelete: () -> Void
    let diffResult: DiffResult?
    let onDropEntry: (Entry) -> Void

    @State private var searchQuery = ""
    @State private var showSearch = false
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            if let entry {
                paneHeader(entry: entry)
                Divider().background(Color.vaultBorder)
                if showSearch {
                    searchBar
                    Divider().background(Color.vaultBorder)
                }
                contentArea(entry: entry)
            } else {
                emptyDropZone
            }
        }
        .background(Color.vaultBg)
        // Drop an Entry (in-app drag from sidebar) — assigns it to this pane
        .dropDestination(for: Entry.self) { items, _ in
            guard let first = items.first else { return false }
            onDropEntry(first)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.vaultPrimary, lineWidth: 2)
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Header

    private func paneHeader(entry: Entry) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.headline)
                    .foregroundStyle(Color.vaultText)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(sizeLabel(entry.size))
                        .font(.caption2)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.vaultBgCard)
                        .foregroundStyle(Color.vaultTextDim)
                        .clipShape(Capsule())
                    Text(relativeDate(entry.updatedAt))
                        .font(.caption2)
                        .foregroundStyle(Color.vaultTextFaint)
                }
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.15)) { showSearch.toggle() }
                if !showSearch { searchQuery = "" }
            } label: {
                Image(systemName: showSearch ? "xmark.circle.fill" : "magnifyingglass")
                    .foregroundStyle(showSearch ? Color.vaultPrimary : Color.vaultTextDim)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("f", modifiers: .command)
            .help(String(localized: "Search JSON (⌘F)", comment: "Pane search button tooltip"))

            Button(rawMode
                   ? String(localized: "Tree", comment: "Toggle tree view")
                   : String(localized: "Raw", comment: "Toggle raw view"),
                   action: onRawModeToggle)
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .tint(Color.vaultPrimary)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(Color.vaultRed)
            }
            .buttonStyle(.plain)
            .help(String(localized: "Delete entry", comment: "Pane delete button tooltip"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.vaultBgElev)
    }

    // MARK: - Search bar

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.vaultTextDim)
                .font(.callout)
            TextField(
                String(localized: "Search JSON…", comment: "JSON search placeholder"),
                text: $searchQuery
            )
            .textFieldStyle(.plain)
            .foregroundStyle(Color.vaultText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.vaultBgDeep)
    }

    // MARK: - Content

    @ViewBuilder
    private func contentArea(entry: Entry) -> some View {
        if rawMode {
            ScrollView {
                Text(entry.cleaned)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(Color.vaultText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(16)
            }
            .background(Color.vaultBg)
        } else {
            JSONTreeView(
                value: entry.rawValue,
                diffResult: diffResult,
                searchQuery: searchQuery,
                onPathCopy: { path in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(path, forType: .string)
                }
            )
        }
    }

    // MARK: - Empty / drop zone

    private var emptyDropZone: some View {
        ZStack {
            Color.vaultBg
            VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc")
                    .font(.largeTitle)
                    .foregroundStyle(Color.vaultTextFaint)
                Text(String(localized: "Drop JSON here", comment: "Drop zone label"))
                    .font(.title3)
                    .foregroundStyle(Color.vaultTextFaint)
                Text(String(localized: "Drag an entry from the sidebar, or drop a .json file", comment: "Drop zone hint"))
                    .font(.callout)
                    .foregroundStyle(Color.vaultTextFaint)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.vaultBorder, style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                .padding(20)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // File drop ONLY on the empty zone — avoids conflict with Entry drop above
        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleFileDrop)
    }

    // MARK: - Helpers

    private func sizeLabel(_ size: Int) -> String {
        size < 1024 ? "\(size) B" : String(format: "%.1f KB", Double(size) / 1024)
    }

    private func relativeDate(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: .now)
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        let callback = onDropEntry
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let u = item as? URL { url = u }
                else if let u = item as? NSURL { url = u as URL }
                else if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                else { url = nil }

                guard let url,
                      url.pathExtension.lowercased() == "json",
                      let data = try? Data(contentsOf: url),
                      let jsonString = String(data: data, encoding: .utf8) else { return }

                let anyVal = try? JSONSerialization.jsonObject(with: data)
                let rawValue = anyVal.map { JSONValue.from(any: $0) } ?? .null
                let title = url.deletingPathExtension().lastPathComponent
                let entry = Entry(title: title, cleaned: jsonString, rawValue: rawValue)
                DispatchQueue.main.async { callback(entry) }
            }
        }
        return !providers.isEmpty
    }
}
