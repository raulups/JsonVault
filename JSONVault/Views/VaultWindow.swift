// VaultWindow — Step H redesign. Custom warm-dark titlebar, VS Code-style sidebar,
// two warm panes, floating DiffBar. All colors via Color+Palette.
import SwiftUI
import AppKit

extension Notification.Name {
    static let vaultTreeExpandAll   = Notification.Name("JSONVault.tree.expandAll")
    static let vaultTreeCollapseAll = Notification.Name("JSONVault.tree.collapseAll")
}

struct VaultWindow: View {
    @State private var vm = VaultViewModel()

    var body: some View {
        VStack(spacing: 0) {
            customTitlebar
            HStack(spacing: 0) {
                SidebarView(vm: vm)
                    .frame(width: 280)
                Rectangle().fill(Color.vaultBorder).frame(width: 1)
                DetailView(vm: vm)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(Color.vaultBg)
        .overlay(alignment: .bottom) {
            if vm.compareMode, let diff = vm.diffResult {
                DiffBar(result: diff, onClear: {
                    withAnimation(.spring(duration: 0.25)) { vm.toggleCompare() }
                })
                .padding(.bottom, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.compareMode)
        .task { await vm.loadEntries() }
        .frame(minWidth: 900, minHeight: 600)
    }

    // MARK: - Custom titlebar (44px)

    private var customTitlebar: some View {
        HStack(spacing: 10) {
            Image(systemName: "curlybraces")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.vaultPrimary)
            Text(String(localized: "JSON Vault", comment: "Window title"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.vaultText)

            Spacer()

            TitlebarIconButton(
                systemName: "rectangle.expand.vertical",
                tooltip: String(localized: "Expand all (⌥E)", comment: "Titlebar tooltip"),
                isActive: false,
                action: { NotificationCenter.default.post(name: .vaultTreeExpandAll, object: nil) }
            )
            TitlebarIconButton(
                systemName: "rectangle.compress.vertical",
                tooltip: String(localized: "Collapse all (⌥C)", comment: "Titlebar tooltip"),
                isActive: false,
                action: { NotificationCenter.default.post(name: .vaultTreeCollapseAll, object: nil) }
            )

            Rectangle().fill(Color.vaultBorder).frame(width: 1, height: 18)

            TitlebarIconButton(
                systemName: vm.compareMode ? "rectangle.split.2x1.fill" : "rectangle.split.2x1",
                tooltip: String(localized: "Toggle compare (⌘D)", comment: "Titlebar tooltip"),
                isActive: vm.compareMode,
                action: { withAnimation(.spring(duration: 0.25)) { vm.toggleCompare() } }
            )
            .keyboardShortcut("d", modifiers: .command)

            ThemeSwitch()
                .foregroundStyle(Color.vaultTextDim)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Color.vaultBgElev)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }
}

// MARK: - Titlebar icon button

private struct TitlebarIconButton: View {
    let systemName: String
    let tooltip: String
    let isActive: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(foregroundColor)
                .frame(width: 24, height: 24)
                .background(
                    hovered ? Color.vaultBgCard : Color.clear,
                    in: RoundedRectangle(cornerRadius: 4)
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovered = $0 }
    }

    private var foregroundColor: Color {
        if isActive { return Color.vaultPrimary }
        return hovered ? Color.vaultText : Color.vaultTextDim
    }
}

// MARK: - Sidebar

private struct SidebarView: View {
    @Bindable var vm: VaultViewModel

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            entryArea
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
            importExportBar
        }
        .background(Color.vaultBgCard)
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
            TextField("", text: $vm.searchQuery, prompt:
                Text(String(localized: "Search", comment: "Search placeholder"))
                    .foregroundStyle(Color.vaultTextDim)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Color.vaultText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.vaultBgDeep)
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .padding(10)
    }

    @ViewBuilder
    private var entryArea: some View {
        if vm.isLoading {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(0..<6, id: \.self) { _ in SidebarSkeletonRow() }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: .infinity)
        } else if vm.filteredEntries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "tray")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Color.vaultPrimary.opacity(0.3))
                Text(String(localized: "No Entries", comment: "Empty state title"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.vaultTextDim)
                Text(String(localized: "Save a JSON payload from the menu bar.", comment: "Empty state description"))
                    .font(.system(size: 11))
                    .foregroundStyle(Color.vaultTextFaint)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(vm.filteredEntries) { entry in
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
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var importExportBar: some View {
        HStack {
            SidebarIconButton(systemName: "arrow.down.circle",
                              tooltip: String(localized: "Import vault", comment: "Sidebar button tooltip")) {
                Task { await vm.importVault() }
            }
            Spacer()
            SidebarIconButton(systemName: "arrow.up.circle",
                              tooltip: String(localized: "Export vault", comment: "Sidebar button tooltip")) {
                Task { await vm.exportVault() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct SidebarIconButton: View {
    let systemName: String
    let tooltip: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(hovered ? Color.vaultPrimary : Color.vaultTextDim)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovered = $0 }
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
                Rectangle().fill(Color.vaultBorder).frame(width: 1)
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
