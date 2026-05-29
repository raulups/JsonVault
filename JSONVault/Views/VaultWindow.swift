// VaultWindow — Step I. Adds sidebar toggle in titlebar (left), dual-zone
// pane drops for auto-compare, and routes cached trees from VaultViewModel
// into PaneView.
import SwiftUI
import AppKit

extension Notification.Name {
    static let vaultTreeExpandAll   = Notification.Name("JSONVault.tree.expandAll")
    static let vaultTreeCollapseAll = Notification.Name("JSONVault.tree.collapseAll")
}

struct VaultWindow: View {
    @State private var vm = VaultViewModel()
    @State private var sidebarVisible: Bool = {
        if let stored = UserDefaults.standard.object(forKey: Self.sidebarKey) as? Bool {
            return stored
        }
        return true
    }()

    private static let sidebarKey = "jsonvault.sidebarVisible"

    var body: some View {
        VStack(spacing: 0) {
            customTitlebar
            HStack(spacing: 0) {
                if sidebarVisible {
                    SidebarView(vm: vm)
                        .frame(width: 280)
                        .transition(.move(edge: .leading))
                    Rectangle().fill(Color.vaultBorder).frame(width: 1)
                        .transition(.move(edge: .leading))
                }
                DetailView(vm: vm)
                    .frame(maxWidth: .infinity)
            }
        }
        // Whole-window vibrancy. .underWindowBackground blends with the desktop
        // / wallpaper sitting behind the window — same effect macOS apps like
        // Finder and Notes use for their windows.
        .background(VisualEffect(material: .underWindowBackground, blendingMode: .behindWindow))
        .overlay(alignment: .bottom) {
            if vm.hasPaneB, let diff = vm.diffResult {
                DiffBar(result: diff, onClear: {
                    withAnimation(.spring(duration: 0.25)) { vm.closePaneB() }
                })
                .padding(.bottom, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.hasPaneB)
        .animation(.spring(duration: 0.3), value: sidebarVisible)
        .task { await vm.loadEntries() }
        .frame(minWidth: 900, minHeight: 600)
    }

    // MARK: - Custom titlebar (44px)

    private var customTitlebar: some View {
        HStack(spacing: 10) {
            // Sidebar toggle. We always use the same SF Symbol and dim it when
            // the sidebar is collapsed — the previous "sidebar.left.and.right"
            // isn't a real SF Symbol, which is why the button was invisible.
            SidebarToggleButton(
                isVisible: sidebarVisible,
                action: toggleSidebar
            )
            .keyboardShortcut("l", modifiers: [.command, .shift])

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
                systemName: vm.hasPaneB ? "rectangle.split.2x1.fill" : "rectangle.split.2x1",
                tooltip: String(localized: "Toggle compare (⌘D)", comment: "Titlebar tooltip"),
                isActive: vm.hasPaneB,
                action: {
                    withAnimation(.spring(duration: 0.25)) {
                        if vm.hasPaneB { vm.closePaneB() } else { vm.toggleCompare() }
                    }
                }
            )
            .keyboardShortcut("d", modifiers: .command)

            ThemeSwitch()
                .foregroundStyle(Color.vaultTextDim)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(VisualEffect(material: .titlebar, blendingMode: .withinWindow))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    private func toggleSidebar() {
        withAnimation(.spring(duration: 0.3)) {
            sidebarVisible.toggle()
        }
        UserDefaults.standard.set(sidebarVisible, forKey: Self.sidebarKey)
    }
}

// MARK: - Sidebar toggle (single icon, dimmed when sidebar hidden)

private struct SidebarToggleButton: View {
    let isVisible: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "sidebar.leading")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(foregroundColor)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(hovered ? Color.vaultBorderHi : Color.vaultBorder, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .help(String(localized: "Toggle sidebar (⌘⇧L)", comment: "Titlebar tooltip"))
        .onHover { hovered = $0 }
    }

    private var foregroundColor: Color {
        if !isVisible { return Color.vaultTextFaint }
        return hovered ? Color.vaultText : Color.vaultTextDim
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
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(borderColor, lineWidth: 0.5)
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

    private var borderColor: Color {
        if isActive { return Color.vaultPrimary.opacity(0.5) }
        return hovered ? Color.vaultBorderHi : Color.vaultBorder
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
        // Same .sidebar material the Finder / Mail / Notes sidebars use.
        .background(VisualEffect(material: .sidebar, blendingMode: .behindWindow))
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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(VisualEffect(material: .underPageBackground, blendingMode: .withinWindow))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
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
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovered ? Color.vaultPrimary : Color.vaultTextDim)
                .frame(width: 28, height: 28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(hovered ? Color.vaultBorderHi : Color.vaultBorder, lineWidth: 0.5)
                )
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
                cachedTree: vm.cachedTreeA,
                isParsing: vm.isParsingA,
                rawMode: vm.rawModeA,
                onRawModeToggle: { vm.rawModeA.toggle() },
                onDelete: { Task { if let e = vm.selectedEntryA { await vm.deleteEntry(e) } } },
                onClose: { vm.closePaneA() },
                diffResult: vm.hasPaneB ? vm.diffResult : nil,
                paneRole: .a,
                onDropEntry: { vm.selectEntryA($0) },
                onDropEntryToCompare: vm.hasPaneB ? nil : { vm.selectEntryB($0) }
            )
            .frame(maxWidth: .infinity)

            if vm.hasPaneB {
                Rectangle().fill(Color.vaultBorder).frame(width: 1)
                PaneView(
                    entry: vm.selectedEntryB,
                    cachedTree: vm.cachedTreeB,
                    isParsing: vm.isParsingB,
                    rawMode: vm.rawModeB,
                    onRawModeToggle: { vm.rawModeB.toggle() },
                    onDelete: { Task { if let e = vm.selectedEntryB { await vm.deleteEntry(e) } } },
                    onClose: { vm.closePaneB() },
                    diffResult: vm.diffResult,
                    paneRole: .b,
                    onDropEntry: { vm.selectEntryB($0) },
                    onDropEntryToCompare: nil
                )
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.hasPaneB)
    }
}
