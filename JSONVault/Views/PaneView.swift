// One vault pane: header (title, actions), in-document search, tree or raw content, drop target.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct PaneView: View {
    let entry: Entry?
    let document: JSONDocument?
    let isParsing: Bool
    let rawMode: Bool
    let onRawModeToggle: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void
    let highlights: DiffHighlights
    /// Path to reveal when the diff bar navigates; `diffFocusID` changes on every step.
    let diffFocusPath: String?
    let diffFocusID: UUID?
    let paneRole: PaneRole
    let onDropEntry: (Entry) -> Void
    let onDropEntryToCompare: ((Entry) -> Void)?

    @State private var searchQuery = ""
    @State private var showSearch = false
    @FocusState private var searchFocused: Bool
    @State private var treeMatches: [String] = []
    @State private var treeMatchSet: Set<String> = []
    @State private var rawMatches: [NSRange] = []
    @State private var currentMatch: Int?
    @State private var searchTask: Task<Void, Never>?

    @State private var treeCommand: TreeCommand?
    @State private var isDropTargeted = false
    @State private var paneWidth: CGFloat = 0
    @State private var copied = false
    @State private var rawSizeOverrideAccepted = false

    private static let rawSizeLimit = 5_000_000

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
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { paneWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, w in paneWidth = w }
            }
        )
        .background(keyboardShortcuts)
        .background(VisualEffect(material: .underWindowBackground, blendingMode: .behindWindow))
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
        .onChange(of: entry?.id) { _, _ in
            rawSizeOverrideAccepted = false
            treeCommand = nil
            scheduleSearch()
        }
        .onChange(of: document.map(ObjectIdentifier.init)) { _, _ in scheduleSearch() }
        .onChange(of: rawMode) { _, _ in scheduleSearch() }
        .onChange(of: searchQuery) { _, _ in scheduleSearch() }
        .onChange(of: diffFocusID) { _, _ in
            guard !rawMode, let diffFocusPath else { return }
            treeCommand = TreeCommand(action: .reveal(diffFocusPath))
        }
        .onReceive(NotificationCenter.default.publisher(for: .vaultTreeExpandAll)) { _ in
            treeCommand = TreeCommand(action: .expandAll)
        }
        .onReceive(NotificationCenter.default.publisher(for: .vaultTreeCollapseAll)) { _ in
            treeCommand = TreeCommand(action: .collapseAll)
        }
    }

    // MARK: - Keyboard

    /// Invisible buttons carrying shortcuts. ⌘F belongs to the primary pane only to avoid clashes.
    @ViewBuilder
    private var keyboardShortcuts: some View {
        if entry != nil {
            ZStack {
                if paneRole == .a {
                    Button("", action: openSearch).keyboardShortcut("f", modifiers: .command)
                }
                if showSearch {
                    Button("") { moveMatch(by: 1) }.keyboardShortcut("g", modifiers: .command)
                    Button("") { moveMatch(by: -1) }.keyboardShortcut("g", modifiers: [.command, .shift])
                }
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
    }

    // MARK: - Header

    private func paneHeader(entry: Entry) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.vaultText)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(sizeLabel(entry.size))
                    Text("\u{00B7}")
                    Text(relativeDate(entry.updatedAt))
                }
                .font(.system(size: 10))
                .foregroundStyle(Color.vaultTextFaint)
            }
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                if paneWidth > 460 {
                    actionButtons(entry: entry)
                } else {
                    searchToggleButton
                    copyButton(entry: entry)
                    overflowMenuButton(entry: entry)
                }
            }
            .padding(.trailing, 10)
        }
        .frame(height: 52)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    @ViewBuilder
    private func actionButtons(entry: Entry) -> some View {
        searchToggleButton
        copyButton(entry: entry)
        if !rawMode {
            expandAllButton
            collapseAllButton
        }
        ToggleRawButton(rawMode: rawMode, action: { toggleRawMode(for: entry) })
        DeletePaneButton { confirmDelete(entry: entry) }
        ClosePaneButton(action: onClose)
    }

    private var searchToggleButton: some View {
        PaneHeaderIconButton(
            systemName: showSearch ? "xmark.circle.fill" : "magnifyingglass",
            isActive: showSearch
        ) {
            showSearch ? closeSearch() : openSearch()
        }
        .help(paneRole == .a
              ? String(localized: "Search JSON (⌘F)", comment: "Pane search tooltip")
              : String(localized: "Search JSON", comment: "Pane search tooltip (secondary pane)"))
    }

    private func copyButton(entry: Entry) -> some View {
        PaneHeaderIconButton(
            systemName: copied ? "checkmark" : "doc.on.doc",
            isActive: copied
        ) {
            copyToPasteboard(entry.cleaned)
        }
        .help(String(localized: "Copy entire JSON", comment: "Pane copy-all tooltip"))
    }

    private var collapseAllButton: some View {
        PaneHeaderIconButton(systemName: "rectangle.compress.vertical", isActive: false) {
            treeCommand = TreeCommand(action: .collapseAll)
        }
        .help(String(localized: "Collapse all", comment: "Pane collapse tooltip"))
    }

    private var expandAllButton: some View {
        PaneHeaderIconButton(systemName: "rectangle.expand.vertical", isActive: false) {
            treeCommand = TreeCommand(action: .expandAll)
        }
        .help(String(localized: "Expand all", comment: "Pane expand tooltip"))
    }

    @ViewBuilder
    private func overflowMenuButton(entry: Entry) -> some View {
        Menu {
            Button {
                copyToPasteboard(entry.cleaned)
            } label: {
                Label(String(localized: "Copy JSON", comment: "Overflow menu"), systemImage: "doc.on.doc")
            }
            if let document {
                Button {
                    copyToPasteboard(JSONFormatter.format(document.value, pretty: false))
                } label: {
                    Label(String(localized: "Copy minified JSON", comment: "Overflow menu"),
                          systemImage: "arrow.right.and.line.vertical.and.arrow.left")
                }
            }
            Divider()
            if !rawMode {
                Button {
                    treeCommand = TreeCommand(action: .expandAll)
                } label: {
                    Label(String(localized: "Expand all", comment: "Overflow menu"),
                          systemImage: "arrow.up.left.and.arrow.down.right")
                }
                Button {
                    treeCommand = TreeCommand(action: .collapseAll)
                } label: {
                    Label(String(localized: "Collapse all", comment: "Overflow menu"),
                          systemImage: "arrow.down.right.and.arrow.up.left")
                }
            }
            Button {
                toggleRawMode(for: entry)
            } label: {
                Label(rawMode
                      ? String(localized: "Tree view", comment: "Overflow menu")
                      : String(localized: "Raw text", comment: "Overflow menu"),
                      systemImage: rawMode ? "list.bullet.indent" : "doc.plaintext")
            }
            Divider()
            Button(role: .destructive) {
                confirmDelete(entry: entry)
            } label: {
                Label(String(localized: "Delete entry", comment: "Overflow menu"), systemImage: "trash")
            }
            Button {
                onClose()
            } label: {
                Label(String(localized: "Close pane", comment: "Overflow menu"), systemImage: "xmark")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Color.vaultBorder, lineWidth: 0.5)
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(String(localized: "More actions", comment: "Overflow menu tooltip"))
    }

    // MARK: - Search bar

    private var matchCount: Int { rawMode ? rawMatches.count : treeMatches.count }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
            TextField("", text: $searchQuery, prompt:
                Text(String(localized: "Search keys and values…", comment: "JSON search placeholder"))
                    .foregroundStyle(Color.vaultTextDim)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Color.vaultText)
            .focused($searchFocused)
            .onSubmit { moveMatch(by: 1) }
            .onKeyPress(.return, phases: .down) { press in
                guard press.modifiers.contains(.shift) else { return .ignored }
                moveMatch(by: -1)
                return .handled
            }
            .onExitCommand(perform: closeSearch)

            if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(matchLabel)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(matchCount == 0 ? Color.vaultRed : Color.vaultTextDim)
                    .fixedSize()
                SearchNavButton(systemName: "chevron.up", disabled: matchCount == 0) { moveMatch(by: -1) }
                    .help(String(localized: "Previous match (⇧↩)", comment: "Search nav tooltip"))
                SearchNavButton(systemName: "chevron.down", disabled: matchCount == 0) { moveMatch(by: 1) }
                    .help(String(localized: "Next match (↩)", comment: "Search nav tooltip"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.22))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(searchFocused ? Color.vaultPrimary.opacity(0.6) : Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var matchLabel: String {
        guard matchCount > 0 else {
            return String(localized: "No matches", comment: "Search: zero results")
        }
        let position = (currentMatch ?? 0) + 1
        let total = matchCount >= JSONSearch.maxResults ? "\(matchCount)+" : "\(matchCount)"
        return "\(position)/\(total)"
    }

    private func openSearch() {
        withAnimation(.easeInOut(duration: 0.15)) { showSearch = true }
        searchFocused = true
        scheduleSearch()
    }

    private func closeSearch() {
        withAnimation(.easeInOut(duration: 0.15)) { showSearch = false }
        searchQuery = ""
        searchFocused = false
    }

    private func moveMatch(by step: Int) {
        let count = matchCount
        guard count > 0 else { return }
        let next = currentMatch.map { ($0 + step + count) % count } ?? (step > 0 ? 0 : count - 1)
        currentMatch = next
        revealCurrentTreeMatch()
    }

    private func revealCurrentTreeMatch() {
        guard !rawMode, let index = currentMatch, treeMatches.indices.contains(index) else { return }
        treeCommand = TreeCommand(action: .reveal(treeMatches[index]))
    }

    /// Debounced search off the main thread; tree mode searches the parsed value, raw mode the text.
    private func scheduleSearch() {
        searchTask?.cancel()
        let query = searchQuery
        guard showSearch, !query.trimmingCharacters(in: .whitespaces).isEmpty, let entry else {
            treeMatches = []
            treeMatchSet = []
            rawMatches = []
            currentMatch = nil
            return
        }
        let isRaw = rawMode
        let text = entry.cleaned
        let document = document
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            if isRaw {
                let ranges = await Task.detached(priority: .userInitiated) {
                    JSONSearch.ranges(in: text, query: query)
                }.value
                guard !Task.isCancelled else { return }
                rawMatches = ranges
                treeMatches = []
                treeMatchSet = []
            } else {
                let paths: [String]
                if let document {
                    paths = await Task.detached(priority: .userInitiated) {
                        JSONSearch.paths(in: document.value, query: query)
                    }.value
                } else {
                    paths = []
                }
                guard !Task.isCancelled else { return }
                treeMatches = paths
                treeMatchSet = Set(paths)
                rawMatches = []
            }
            currentMatch = matchCount > 0 ? 0 : nil
            revealCurrentTreeMatch()
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func contentArea(entry: Entry) -> some View {
        Group {
            if isParsing && !rawMode {
                VaultLoadingView(message: String(localized: "Parsing…", comment: "Tree loading"))
            } else if rawMode {
                JSONRawTextView(
                    textID: entry.id,
                    text: entry.cleaned,
                    matches: rawMatches,
                    currentMatch: currentMatch
                )
            } else if let document {
                JSONTreeView(
                    document: document,
                    highlights: highlights,
                    searchMatches: treeMatchSet,
                    command: treeCommand
                )
            } else {
                unparseableState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.2), value: isParsing)
    }

    private var unparseableState: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Color.vaultRed)
            Text(String(localized: "This entry is not valid JSON. Open it in Raw mode to inspect it.",
                        comment: "Pane: stored entry failed to parse"))
                .font(.system(size: 12))
                .foregroundStyle(Color.vaultTextDim)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Empty drop zone

    private var emptyDropZoneVisual: some View {
        ZStack {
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.vaultBorder, style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                .padding(20)
        )
    }

    // MARK: - Actions

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        withAnimation(.snappy(duration: 0.15)) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.easeInOut(duration: 0.2)) { copied = false }
        }
    }

    private func toggleRawMode(for entry: Entry) {
        let goingRaw = !rawMode
        if goingRaw && entry.size > Self.rawSizeLimit && !rawSizeOverrideAccepted {
            let alert = NSAlert()
            alert.messageText = String(localized: "File too large", comment: "Raw view size alert title")
            alert.informativeText = String(
                format: String(localized: "This JSON is %@ and may cause performance issues. Raw text view is limited to 5 MB.",
                               comment: "Raw view size alert message"),
                sizeLabel(entry.size)
            )
            alert.addButton(withTitle: String(localized: "View anyway", comment: "Raw view alert proceed"))
            alert.addButton(withTitle: String(localized: "Cancel", comment: "Cancel button"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            rawSizeOverrideAccepted = true
        }
        onRawModeToggle()
    }

    private func confirmDelete(entry: Entry) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Delete entry?", comment: "Delete confirmation title")
        alert.informativeText = String(
            format: String(localized: "\u{201C}%@\u{201D} will be permanently removed from the vault.",
                           comment: "Delete confirmation message"),
            entry.title
        )
        let deleteBtn = alert.addButton(withTitle: String(localized: "Delete", comment: "Delete button"))
        alert.addButton(withTitle: String(localized: "Cancel", comment: "Cancel button"))
        deleteBtn.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        onDelete()
    }

    // MARK: - Helpers

    private func sizeLabel(_ size: Int) -> String {
        if size < 1024 { return "\(size) B" }
        if size < 1024 * 1024 { return String(format: "%.1f KB", Double(size) / 1024) }
        return String(format: "%.1f MB", Double(size) / (1024 * 1024))
    }

    private func relativeDate(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: .now)
    }

    /// Dropped .json files go through the cleaner so they are validated and formatted like pasted JSON.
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
                      let text = String(data: data, encoding: .utf8) else { return }

                let result = JSONCleaner.clean(text)
                guard result.ok else {
                    NSLog("[JSONVault] Dropped file is not valid JSON: %@", result.error ?? "unknown")
                    return
                }
                let title = url.deletingPathExtension().lastPathComponent
                let entry = Entry(title: title, cleaned: result.cleaned)
                DispatchQueue.main.async { callback(entry) }
            }
        }
        return !providers.isEmpty
    }
}

private struct SearchNavButton: View {
    let systemName: String
    let disabled: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(hovered ? Color.vaultText : Color.vaultTextDim)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hovered = $0 }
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

private struct CompactPaneHeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    let action: () -> Void
    var accent: Color? = nil
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 26, height: 26)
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
        if let accent, hovered { return accent }
        if isActive { return Color.vaultPrimary }
        return hovered ? Color.vaultText : Color.vaultTextDim
    }

    private var borderColor: Color {
        if let accent, hovered { return accent.opacity(0.5) }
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
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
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
        .help(String(localized: "Close panel", comment: "Pane close tooltip"))
    }
}
