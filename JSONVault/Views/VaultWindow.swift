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
                DiffBar(result: diff, onClear: {
                    withAnimation(.spring(duration: 0.25)) { vm.toggleCompare() }
                })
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
            ToolbarItem(placement: .primaryAction) {
                ThemeSwitch()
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
        .background(Color.vaultBgElev)
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.vaultTextDim)
                .font(.callout)
            TextField(String(localized: "Search", comment: "Search placeholder"), text: $vm.searchQuery)
                .textFieldStyle(.plain)
                .foregroundStyle(Color.vaultText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.vaultBgDeep)
    }

    @ViewBuilder
    private var entryList: some View {
        if vm.filteredEntries.isEmpty {
            ContentUnavailableView(
                String(localized: "No Entries", comment: "Empty state title"),
                systemImage: "tray",
                description: Text(String(localized: "Save a JSON payload from the menu bar.", comment: "Empty state description"))
            )
            .foregroundStyle(Color.vaultTextFaint)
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
                .listRowBackground(Color.vaultBgElev)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Color.vaultBgElev)
        }
    }

    private var importExportBar: some View {
        HStack {
            Button {
                Task { await vm.importVault() }
            } label: {
                Label(String(localized: "Import", comment: "Import button"), systemImage: "arrow.down.circle")
                    .foregroundStyle(Color.vaultPrimary)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)

            Spacer()

            Button {
                Task { await vm.exportVault() }
            } label: {
                Label(String(localized: "Export", comment: "Export button"), systemImage: "arrow.up.circle")
                    .foregroundStyle(Color.vaultPrimary)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.vaultBgDeep)
    }
}

// MARK: - Detail

private struct DetailView: View {
    var vm: VaultViewModel

    var body: some View {
        HStack(spacing: 0) {
            PaneView(
                entry: vm.selectedEntryA,
                rawMode: vm.rawModeA,
                onRawModeToggle: { vm.rawModeA.toggle() },
                onDelete: { Task { if let e = vm.selectedEntryA { await vm.deleteEntry(e) } } },
                diffResult: vm.compareMode ? vm.diffResult : nil,
                onDropEntry: { vm.selectEntryA($0) }
            )
            .frame(maxWidth: .infinity)

            if vm.compareMode {
                Divider().background(Color.vaultBorder)
                PaneView(
                    entry: vm.selectedEntryB,
                    rawMode: vm.rawModeB,
                    onRawModeToggle: { vm.rawModeB.toggle() },
                    onDelete: { Task { if let e = vm.selectedEntryB { await vm.deleteEntry(e) } } },
                    diffResult: vm.compareMode ? vm.diffResult : nil,
                    onDropEntry: { vm.selectEntryB($0) }
                )
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.compareMode)
    }
}
