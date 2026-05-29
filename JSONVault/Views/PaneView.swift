// PaneView — Step I. Receives a pre-built JSONNode tree from VaultViewModel so
// selection feels instant on large payloads. Supports a Close X (clears the
// pane), Delete (removes the entry), and dual-zone drop (right 35% → compare).
import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct PaneView: View {
    let entry: Entry?
    let cachedTree: JSONNode?
    let isParsing: Bool
    let rawMode: Bool
    let onRawModeToggle: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void
    let diffResult: DiffResult?
    let onDropEntry: (Entry) -> Void
    /// When set, drops on the right ~35% of the pane go here instead (used to
    /// enable compare mode by dragging onto the right half of pane A).
    let onDropEntryToCompare: ((Entry) -> Void)?

    @State private var searchQuery = ""
    @State private var showSearch = false
    @State private var isDropTargeted = false
    @State private var paneWidth: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            if let entry {
                paneHeader(entry: entry)
                if showSearch {
                    searchBar
                    Rectangle().fill(Color.vaultBorder).frame(height: 1)
                }
                contentArea(entry: entry)
            } else {
                emptyDropZoneVisual
            }
        }
        // No solid fill — pane sits on top of the window's vibrancy.
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { paneWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, w in paneWidth = w }
            }
        )
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.vaultPrimary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.vaultPrimary, lineWidth: 2)
                    )
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        // BOTH drop modifiers live on the outermost container so they fire even
        // when the pane is empty. The previous version had .onDrop inside the
        // emptyDropZone view, which became unreachable once the pane had any
        // entry — and worse, blocked Entry drops when empty.
        .dropDestination(for: Entry.self) { items, location in
            guard let first = items.first else { return false }
            if let onDropEntryToCompare, paneWidth > 0, location.x > paneWidth * 0.65 {
                onDropEntryToCompare(first)
            } else {
                onDropEntry(first)
            }
            return true
        } isTargeted: { isDropTargeted = $0 }
        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleFileDrop)
    }

    // MARK: - Header (48px)

    private func paneHeader(entry: Entry) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.vaultText)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    metaBadge(text: sizeLabel(entry.size))
                    Text(relativeDate(entry.updatedAt))
                        .font(.system(size: 10))
                        .foregroundStyle(Color.vaultTextFaint)
                }
            }

            Spacer()

            PaneHeaderIconButton(
                systemName: showSearch ? "xmark.circle.fill" : "magnifyingglass",
                isActive: showSearch
            ) {
                withAnimation(.easeInOut(duration: 0.15)) { showSearch.toggle() }
                if !showSearch { searchQuery = "" }
            }
            .keyboardShortcut("f", modifiers: .command)
            .help(String(localized: "Search JSON (⌘F)", comment: "Pane search tooltip"))

            ToggleRawButton(rawMode: rawMode, action: onRawModeToggle)

            DeletePaneButton(action: onDelete)

            ClosePaneButton(action: onClose)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(VisualEffect(material: .headerView, blendingMode: .withinWindow))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    private func metaBadge(text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.vaultTextFaint)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
    }

    // MARK: - Search bar

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
            TextField("", text: $searchQuery, prompt:
                Text(String(localized: "Search JSON…", comment: "JSON search placeholder"))
                    .foregroundStyle(Color.vaultTextDim)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Color.vaultText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(VisualEffect(material: .underPageBackground, blendingMode: .withinWindow))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Content

    @ViewBuilder
    private func contentArea(entry: Entry) -> some View {
        if isParsing {
            TreeSkeletonStack()
        } else if rawMode {
            ScrollView {
                Text(entry.cleaned)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Color.vaultText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(16)
            }
        } else {
            JSONTreeView(
                root: cachedTree,
                diffResult: diffResult,
                searchQuery: searchQuery,
                onPathCopy: { path in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(path, forType: .string)
                }
            )
        }
    }

    // MARK: - Empty drop zone (visual only — drop modifiers live on the body)

    private var emptyDropZoneVisual: some View {
        ZStack {
            Color.clear
            VStack(spacing: 14) {
                Image(systemName: "curlybraces")
                    .font(.system(size: 38, weight: .ultraLight))
                    .foregroundStyle(Color.vaultPrimary.opacity(0.3))
                Text(String(localized: "Drop JSON here", comment: "Drop zone label"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.vaultTextDim)
                Text(String(localized: "Drag an entry from the sidebar, or drop a .json file", comment: "Drop zone hint"))
                    .font(.system(size: 11))
                    .foregroundStyle(Color.vaultTextFaint)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.vaultBorder, style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                .padding(20)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

// MARK: - Header buttons

private struct PaneHeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(borderColor, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }

    private var color: Color {
        if isActive { return Color.vaultPrimary }
        return hovered ? Color.vaultText : Color.vaultTextDim
    }

    private var borderColor: Color {
        if isActive { return Color.vaultPrimary.opacity(0.5) }
        return hovered ? Color.vaultBorderHi : Color.vaultBorder
    }
}

private struct ToggleRawButton: View {
    let rawMode: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(rawMode
                 ? String(localized: "Tree", comment: "Toggle raw → tree")
                 : String(localized: "Raw", comment: "Toggle tree → raw"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(rawMode ? Color.vaultBgDeep : Color.vaultPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background {
                    if rawMode {
                        RoundedRectangle(cornerRadius: 7).fill(Color.vaultPrimary)
                    } else {
                        RoundedRectangle(cornerRadius: 7).fill(.ultraThinMaterial)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(
                            rawMode
                            ? Color.vaultPrimary
                            : (hovered ? Color.vaultPrimary : Color.vaultBorder),
                            lineWidth: 0.5
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeInOut(duration: 0.12), value: hovered)
    }
}

private struct DeletePaneButton: View {
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "trash")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovered ? Color.vaultRed : Color.vaultTextFaint)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(hovered ? Color.vaultRed.opacity(0.5) : Color.vaultBorder, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(String(localized: "Delete entry", comment: "Pane delete tooltip"))
    }
}

private struct ClosePaneButton: View {
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovered ? Color.vaultText : Color.vaultTextFaint)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(hovered ? Color.vaultBorderHi : Color.vaultBorder, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(String(localized: "Close pane", comment: "Pane close tooltip"))
    }
}
