// PaneView — Step P. Per-pane expand/collapse state, NSAlert before delete,
// async Raw-mode load with 5 MB safety guard, paneRole forwarded so the tree
// can render pane-B-specific diff highlights.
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
    let paneRole: PaneRole
    let onDropEntry: (Entry) -> Void
    let onDropEntryToCompare: ((Entry) -> Void)?

    @State private var searchQuery = ""
    @State private var showSearch = false
    @State private var isDropTargeted = false
    @State private var paneWidth: CGFloat = 0

    // Step P additions.
    @State private var expandedPaths: Set<String> = []
    @State private var isLoadingRaw = false
    /// Persisted per-entry user override of the 5 MB safety alert. Cleared on
    /// entry switch so the next big file re-prompts.
    @State private var rawSizeOverrideAccepted = false

    /// Hard ceiling for the Raw text view. Above this, we ask the user before
    /// rendering — TextEditor blocks the main thread on huge strings.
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
        // Reset per-pane expansion + size override whenever the entry changes
        // so the user sees the new tree fully expanded.
        .onChange(of: entry?.id) { _, _ in
            rawSizeOverrideAccepted = false
            resetExpansionForCurrentTree()
        }
        .onChange(of: cachedTree?.path) { _, _ in
            resetExpansionForCurrentTree()
        }
        // Listen for the titlebar "expand/collapse all panes" notifications
        // so the global buttons still work — they just write through every
        // pane's local state instead of every JSONTreeView listening directly.
        .onReceive(NotificationCenter.default.publisher(for: .vaultTreeExpandAll)) { _ in
            expandAllInCurrentTree()
        }
        .onReceive(NotificationCenter.default.publisher(for: .vaultTreeCollapseAll)) { _ in
            expandedPaths.removeAll()
        }
    }

    // MARK: - Header (48px, adaptive)
    //
    // GeometryReader picks one of three layouts at the actual header width.
    // The split points (220 / 420 px) leave enough room in wide mode for the
    // title + metadata badges + all six toolbar buttons, fall back to a
    // metadata-free icon row in mid, and collapse everything into an
    // ellipsis Menu in narrow.

    private func paneHeader(entry: Entry) -> some View {
        GeometryReader { geo in
            Group {
                if geo.size.width > 420 {
                    wideHeaderContent(entry: entry)
                } else if geo.size.width > 220 {
                    midHeaderContent(entry: entry)
                } else {
                    narrowHeaderContent(entry: entry)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 48)
        .background(VisualEffect(material: .headerView, blendingMode: .withinWindow))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    @ViewBuilder
    private func wideHeaderContent(entry: Entry) -> some View {
        HStack(spacing: 6) {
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
            searchToggleButton
            collapseAllButton
            expandAllButton
            ToggleRawButton(rawMode: rawMode, action: { toggleRawMode(for: entry) })
            DeletePaneButton { confirmDelete(entry: entry) }
            ClosePaneButton(action: onClose)
        }
    }

    @ViewBuilder
    private func midHeaderContent(entry: Entry) -> some View {
        HStack(spacing: 4) {
            Text(entry.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.vaultText)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            CompactPaneHeaderIconButton(
                systemName: showSearch ? "xmark.circle.fill" : "magnifyingglass",
                isActive: showSearch
            ) {
                withAnimation(.easeInOut(duration: 0.15)) { showSearch.toggle() }
                if !showSearch { searchQuery = "" }
            }
            .help(String(localized: "Search JSON (⌘F)", comment: "Pane search tooltip"))
            CompactPaneHeaderIconButton(
                systemName: "arrow.down.right.and.arrow.up.left",
                isActive: false,
                action: collapseAllInCurrentTree
            )
            .help(String(localized: "Collapse all", comment: "Pane collapse tooltip"))
            CompactPaneHeaderIconButton(
                systemName: "arrow.up.left.and.arrow.down.right",
                isActive: false,
                action: expandAllInCurrentTree
            )
            .help(String(localized: "Expand all", comment: "Pane expand tooltip"))
            CompactPaneHeaderIconButton(
                systemName: rawMode ? "list.bullet.indent" : "doc.plaintext",
                isActive: rawMode
            ) {
                toggleRawMode(for: entry)
            }
            .help(rawMode
                  ? String(localized: "Switch to tree", comment: "Toggle raw → tree tooltip")
                  : String(localized: "Switch to raw",  comment: "Toggle tree → raw tooltip"))
            CompactPaneHeaderIconButton(
                systemName: "trash",
                isActive: false,
                action: { confirmDelete(entry: entry) },
                accent: .vaultRed
            )
            .help(String(localized: "Delete entry", comment: "Pane delete tooltip"))
            CompactPaneHeaderIconButton(
                systemName: "xmark",
                isActive: false,
                action: onClose
            )
            .help(String(localized: "Close pane", comment: "Pane close tooltip"))
        }
    }

    @ViewBuilder
    private func narrowHeaderContent(entry: Entry) -> some View {
        HStack(spacing: 4) {
            Text(entry.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.vaultText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 80, alignment: .leading)
            Spacer(minLength: 4)
            overflowMenuButton(entry: entry)
        }
    }

    // MARK: - Header shared subviews

    private var searchToggleButton: some View {
        PaneHeaderIconButton(
            systemName: showSearch ? "xmark.circle.fill" : "magnifyingglass",
            isActive: showSearch
        ) {
            withAnimation(.easeInOut(duration: 0.15)) { showSearch.toggle() }
            if !showSearch { searchQuery = "" }
        }
        .keyboardShortcut("f", modifiers: .command)
        .help(String(localized: "Search JSON (⌘F)", comment: "Pane search tooltip"))
    }

    private var collapseAllButton: some View {
        PaneHeaderIconButton(
            systemName: "arrow.down.right.and.arrow.up.left",
            isActive: false,
            action: collapseAllInCurrentTree
        )
        .help(String(localized: "Collapse all", comment: "Pane collapse tooltip"))
    }

    private var expandAllButton: some View {
        PaneHeaderIconButton(
            systemName: "arrow.up.left.and.arrow.down.right",
            isActive: false,
            action: expandAllInCurrentTree
        )
        .help(String(localized: "Expand all", comment: "Pane expand tooltip"))
    }

    @ViewBuilder
    private func overflowMenuButton(entry: Entry) -> some View {
        Menu {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { showSearch.toggle() }
                if !showSearch { searchQuery = "" }
            } label: {
                Label(String(localized: "Search JSON (⌘F)", comment: "Overflow menu"),
                      systemImage: "magnifyingglass")
            }
            Button {
                expandAllInCurrentTree()
            } label: {
                Label(String(localized: "Expand all", comment: "Overflow menu"),
                      systemImage: "arrow.up.left.and.arrow.down.right")
            }
            Button {
                collapseAllInCurrentTree()
            } label: {
                Label(String(localized: "Collapse all", comment: "Overflow menu"),
                      systemImage: "arrow.down.right.and.arrow.up.left")
            }
            Divider()
            Button {
                toggleRawMode(for: entry)
            } label: {
                Label(rawMode
                      ? String(localized: "Tree view", comment: "Overflow menu")
                      : String(localized: "Raw text",  comment: "Overflow menu"),
                      systemImage: rawMode ? "list.bullet.indent" : "doc.plaintext")
            }
            Divider()
            Button(role: .destructive) {
                confirmDelete(entry: entry)
            } label: {
                Label(String(localized: "Delete entry", comment: "Overflow menu"),
                      systemImage: "trash")
            }
            Button {
                onClose()
            } label: {
                Label(String(localized: "Close pane", comment: "Overflow menu"),
                      systemImage: "xmark")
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
            rawContent(entry: entry)
        } else {
            JSONTreeView(
                root: cachedTree,
                diffResult: diffResult,
                searchQuery: searchQuery,
                paneRole: paneRole,
                expandedPaths: $expandedPaths,
                onCopyValue: { node in
                    let text = node.copyableValueString()
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                },
                onCopyPath: { path in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(path, forType: .string)
                }
            )
        }
    }

    @ViewBuilder
    private func rawContent(entry: Entry) -> some View {
        if isLoadingRaw {
            VStack(alignment: .leading, spacing: 10) {
                SkeletonRow(width: 240, height: 12)
                SkeletonRow(width: 360, height: 12)
                SkeletonRow(width: 300, height: 12)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(spacing: 0) {
                if entry.size > Self.rawSizeLimit {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.vaultRed)
                        Text(String(localized: "Large file — editing disabled", comment: "Raw view large file badge"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.vaultTextDim)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(VisualEffect(material: .headerView, blendingMode: .withinWindow))
                    Rectangle().fill(Color.vaultBorder).frame(height: 1)
                }
                ScrollView {
                    Text(entry.cleaned)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.vaultText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(16)
                }
            }
        }
    }

    // MARK: - Empty drop zone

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

    // MARK: - Expansion helpers

    private func resetExpansionForCurrentTree() {
        guard let root = cachedTree else {
            expandedPaths = []
            return
        }
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    private func expandAllInCurrentTree() {
        guard let root = cachedTree else { return }
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    private func collapseAllInCurrentTree() {
        expandedPaths.removeAll()
    }

    // MARK: - Raw-mode loader + size guard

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
            alert.addButton(withTitle: String(localized: "Cancel",       comment: "Cancel button"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            rawSizeOverrideAccepted = true
        }
        onRawModeToggle()
        if goingRaw { triggerRawShimmer() }
    }

    private func triggerRawShimmer() {
        isLoadingRaw = true
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            await MainActor.run { isLoadingRaw = false }
        }
    }

    // MARK: - Delete confirmation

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
