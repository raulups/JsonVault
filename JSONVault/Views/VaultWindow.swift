// VaultWindow — main vault window: sidebar + content panes, compare mode, diff bar
import SwiftUI
import AppKit

struct VaultWindow: View {
    @State private var vm = VaultViewModel()

    var body: some View {
        NavigationSplitView {
            SidebarView(vm: vm)
                .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 400)
        } detail: {
            DetailView(vm: vm)
        }
        .overlay(alignment: .bottom) {
            if vm.compareMode, let diff = vm.diffResult {
                DiffBar(result: diff)
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.compareMode)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    withAnimation(.spring(duration: 0.25)) { vm.toggleCompare() }
                } label: {
                    Image(systemName: vm.compareMode ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                }
                .help(String(localized: "Toggle compare mode (⌘D)", comment: "Toolbar tooltip"))
                .keyboardShortcut("d", modifiers: .command)
            }
        }
        .task { await vm.loadEntries() }
        .frame(minWidth: 900, minHeight: 600)
    }
}

// MARK: - Sidebar

private struct SidebarView: View {
    @Bindable var vm: VaultViewModel

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            entryList
            Divider()
            importExportBar
        }
        .background(.background)
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.callout)
            TextField(String(localized: "Search", comment: "Search placeholder"), text: $vm.searchQuery)
                .textFieldStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var entryList: some View {
        if vm.filteredEntries.isEmpty {
            ContentUnavailableView(
                String(localized: "No Entries", comment: "Empty state title"),
                systemImage: "tray",
                description: Text(String(localized: "Save a JSON payload from the menu bar.", comment: "Empty state description"))
            )
            .frame(maxHeight: .infinity)
        } else {
            List(vm.filteredEntries) { entry in
                EntryRowView(
                    entry: entry,
                    isSelectedA: vm.selectedEntryA?.id == entry.id,
                    isSelectedB: vm.selectedEntryB?.id == entry.id,
                    onSelectA: { vm.selectEntryA(entry) },
                    onSelectB: { vm.selectEntryB(entry) },
                    onToggleStar: { Task { await vm.toggleStar(entry) } },
                    onRename: { newTitle in Task { await vm.renameEntry(entry, title: newTitle) } },
                    onDuplicate: { Task { await vm.duplicateEntry(entry) } },
                    onDelete: { Task { await vm.deleteEntry(entry) } }
                )
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
            }
            .listStyle(.sidebar)
        }
    }

    private var importExportBar: some View {
        HStack {
            Button {
                Task { await vm.importVault() }
            } label: {
                Label(String(localized: "Import", comment: "Import button"), systemImage: "arrow.down.circle")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)

            Spacer()

            Button {
                Task { await vm.exportVault() }
            } label: {
                Label(String(localized: "Export", comment: "Export button"), systemImage: "arrow.up.circle")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Detail

private struct DetailView: View {
    var vm: VaultViewModel

    var body: some View {
        HStack(spacing: 0) {
            EntryPane(
                entry: vm.selectedEntryA,
                rawMode: vm.rawModeA,
                onToggleRaw: { vm.rawModeA.toggle() }
            )
            .frame(maxWidth: .infinity)

            if vm.compareMode {
                Divider()
                EntryPane(
                    entry: vm.selectedEntryB,
                    rawMode: vm.rawModeB,
                    onToggleRaw: { vm.rawModeB.toggle() }
                )
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.compareMode)
    }
}

// MARK: - Entry pane

private struct EntryPane: View {
    let entry: Entry?
    let rawMode: Bool
    let onToggleRaw: () -> Void

    var body: some View {
        if let entry {
            VStack(spacing: 0) {
                paneHeader(entry: entry)
                Divider()
                ScrollView {
                    Text(entry.cleaned)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(16)
                }
            }
        } else {
            ContentUnavailableView(
                String(localized: "No Entry Selected", comment: "Empty pane title"),
                systemImage: "doc.text",
                description: Text(String(localized: "Select an entry from the sidebar.", comment: "Empty pane description"))
            )
        }
    }

    private func paneHeader(entry: Entry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(dateLabel(entry.updatedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(rawMode
                   ? String(localized: "Tree", comment: "Toggle raw/tree button")
                   : String(localized: "Raw", comment: "Toggle raw/tree button"),
                   action: onToggleRaw)
                .buttonStyle(.bordered)
                .controlSize(.mini)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func dateLabel(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: .now)
    }
}
