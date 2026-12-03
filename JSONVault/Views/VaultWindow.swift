

import SwiftUI
import AppKit

extension Notification.Name {
    static let vaultTreeExpandAll   = Notification.Name("JSONVault.tree.expandAll")
    static let vaultTreeCollapseAll = Notification.Name("JSONVault.tree.collapseAll")
}

struct VaultWindow: View {
    @Bindable var vm: VaultViewModel

    var body: some View {
        VStack(spacing: 0) {
            
            HStack {
                TitlebarLeadingView(sidebarVisible: $vm.sidebarVisible)
                    .padding(.leading, 76)
                
                Spacer()
            }
            
            
            .frame(height: 40)
            .padding(.horizontal, 16)
            
            Rectangle()
                .fill(Color.vaultBorder.opacity(0.5))
                .frame(height: 1)
            
            
            GeometryReader { geo in
                HStack(spacing: 0) {
                    
                    if vm.sidebarVisible {
                        SidebarView(vm: vm)
                            .frame(width: 280)
                            .transition(.move(edge: .leading))
                        Rectangle().fill(Color.vaultBorder).frame(width: 1)
                            .transition(.move(edge: .leading))
                    }
                    
                    
                    DetailView(vm: vm)
                        .frame(maxWidth: .infinity)
                    
                    
                    if vm.showingNewEntryPanel {
                        Rectangle().fill(Color.vaultBorder).frame(width: 1)
                            .transition(.move(edge: .trailing))
                        
                        NewEntryPanel(vm: vm)
                            .frame(width: min(540, max(360, geo.size.width * 0.4)))
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .onChange(of: geo.size.width) { _, width in
                    if width < 1150 && vm.showingNewEntryPanel && vm.sidebarVisible {
                        withAnimation(.spring(duration: 0.3)) {
                            vm.sidebarVisible = false
                        }
                    }
                    if width < 950 && vm.showingNewEntryPanel && vm.hasPaneB {
                        withAnimation(.spring(duration: 0.25)) {
                            vm.closePaneB()
                        }
                    }
                }
                .onChange(of: vm.showingNewEntryPanel) { _, showing in
                    if showing && geo.size.width < 1150 && vm.sidebarVisible {
                        withAnimation(.spring(duration: 0.3)) {
                            vm.sidebarVisible = false
                        }
                    }
                }
                .animation(.spring(duration: 0.3), value: vm.showingNewEntryPanel)
                .animation(.spring(duration: 0.3), value: vm.sidebarVisible)
            }
        }
        .edgesIgnoringSafeArea(.top)
        .overlay(alignment: .bottom) {
            if vm.hasPaneB, let diff = vm.diffResult {
                DiffBar(
                    result: diff,
                    focusedIndex: vm.diffFocus?.index,
                    onPrevious: { vm.focusPreviousDiff() },
                    onNext: { vm.focusNextDiff() },
                    onClear: { withAnimation(.spring(duration: 0.25)) { vm.closePaneB() } }
                )
                .padding(.bottom, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.25), value: vm.hasPaneB)
        .animation(.spring(duration: 0.3), value: vm.sidebarVisible)
        .task { await vm.loadEntries() }
        .frame(minWidth: 900, minHeight: 600)
    }
}

// MARK: - Sidebar
private struct SidebarView: View {
    @Bindable var vm: VaultViewModel
    @State private var isHovered = false

    // Tree expand/collapse state
    @State private var expandedProjects: Set<UUID> = []
    @State private var expandedFeatures: Set<UUID> = []

    // Inline creation state
    @State private var creatingProject = false
    @State private var newProjectName = ""
    @State private var creatingFeatureInProject: UUID? = nil
    @State private var newFeatureName = ""

    // Drag-and-drop state
    @State private var dropTargetFeatureId: UUID? = nil
    @State private var isUnorganizedDropTarget = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                searchBar
                actionBar
                contentArea
                Rectangle().fill(Color.vaultBorder).frame(height: 1)
                importExportBar
                Divider().opacity(0.3)
                coffeeButton
            }
            .background(VisualEffect(material: .sidebar, blendingMode: .behindWindow))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.vaultBorder, lineWidth: 1)
            )
        }
        .padding(10)
        .background(Color(red: 20 / 255.0, green: 17 / 255.0, blue: 14 / 255.0))
    }

    // MARK: - Search bar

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
        .background(Color.black.opacity(0.22))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(10)
    }

    // MARK: - Action bar (New Project + New Entry)

    private var actionBar: some View {
        HStack(spacing: 6) {
            // New Project
            Button {
                creatingProject = true
                newProjectName = ""
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 11, weight: .semibold))
                    Text(String(localized: "Project", comment: "New project button"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
            }
            .buttonStyle(VaultOutlineButtonStyle())

            // New Entry (context-aware: goes into selectedFeature if set)
            Button { vm.showingNewEntryPanel = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                    Text(String(localized: "Entry", comment: "New entry button"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
            }
            .buttonStyle(VaultOutlineButtonStyle())
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    struct VaultOutlineButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(configuration.isPressed ? Color.vaultBgDeep : Color.vaultPrimary)
                .background(configuration.isPressed ? Color.vaultPrimary : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.vaultPrimary.opacity(0.6), lineWidth: 1)
                )
        }
    }

    // MARK: - Content area

    @ViewBuilder
    private var contentArea: some View {
        if vm.isLoading {
            VaultLoadingView(message: String(localized: "Loading…", comment: "Sidebar loading"))
        } else if !vm.searchQuery.isEmpty {
            searchResultsArea
        } else {
            treeArea
        }
    }

    // Flat results when searching
    @ViewBuilder
    private var searchResultsArea: some View {
        if vm.filteredEntries.isEmpty {
            emptyState(message: String(localized: "No results", comment: "Empty search"))
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(vm.filteredEntries) { entry in
                        entryRow(entry)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }
            .frame(maxHeight: .infinity)
        }
    }

    // Tree: projects → features → entries + unorganized section
    @ViewBuilder
    private var treeArea: some View {
        let hasAnything = !vm.projects.isEmpty || !vm.unorganizedEntries.isEmpty
        if !hasAnything && !creatingProject {
            emptyState(message: String(localized: "No projects yet.\nClick «Project» to create one.", comment: "Empty tree state"))
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    // Inline new-project field
                    if creatingProject {
                        inlineTextField(
                            text: $newProjectName,
                            placeholder: String(localized: "Project name", comment: "New project placeholder"),
                            icon: "folder.fill",
                            indent: 0
                        ) {
                            let name = newProjectName.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !name.isEmpty {
                                Task { await vm.createProject(name: name) }
                            }
                            creatingProject = false
                        } onCancel: {
                            creatingProject = false
                        }
                    }

                    // Projects
                    ForEach(vm.projects) { project in
                        let isProjectExpanded = expandedProjects.contains(project.id)
                        let isProjectSelected = vm.selectedProject?.id == project.id && vm.selectedFeature == nil

                        ProjectRowView(
                            project: project,
                            isExpanded: Binding(
                                get: { expandedProjects.contains(project.id) },
                                set: { expanded in
                                    if expanded { expandedProjects.insert(project.id) }
                                    else { expandedProjects.remove(project.id) }
                                }
                            ),
                            isSelected: isProjectSelected,
                            onSelect: {
                                vm.selectedProject = project
                                vm.selectedFeature = nil
                                withAnimation(.spring(duration: 0.2)) {
                                    if expandedProjects.contains(project.id) {
                                        expandedProjects.remove(project.id)
                                    } else {
                                        expandedProjects.insert(project.id)
                                    }
                                }
                            },
                            onRename: { name in Task { await vm.renameProject(project, name: name) } },
                            onAddFeature: {
                                expandedProjects.insert(project.id)
                                creatingFeatureInProject = project.id
                                newFeatureName = ""
                            },
                            onRecolor: { color in Task { await vm.recolorProject(project, color: color) } },
                            onDelete: { Task { await vm.deleteProject(project) } }
                        )

                        if isProjectExpanded {
                            // Inline new-feature field
                            if creatingFeatureInProject == project.id {
                                inlineTextField(
                                    text: $newFeatureName,
                                    placeholder: String(localized: "Feature name", comment: "New feature placeholder"),
                                    icon: "square.stack.3d.up.fill",
                                    indent: 34
                                ) {
                                    let name = newFeatureName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !name.isEmpty {
                                        Task { await vm.createFeature(name: name, inProject: project) }
                                    }
                                    creatingFeatureInProject = nil
                                } onCancel: {
                                    creatingFeatureInProject = nil
                                }
                            }

                            // Features inside project
                            ForEach(vm.features(for: project)) { feature in
                                let isFeatureExpanded = expandedFeatures.contains(feature.id)
                                let isFeatureSelected = vm.selectedFeature?.id == feature.id

                                FeatureRowView(
                                    feature: feature,
                                    isExpanded: Binding(
                                        get: { expandedFeatures.contains(feature.id) },
                                        set: { expanded in
                                            if expanded { expandedFeatures.insert(feature.id) }
                                            else { expandedFeatures.remove(feature.id) }
                                        }
                                    ),
                                    isSelected: isFeatureSelected,
                                    isDropTarget: dropTargetFeatureId == feature.id,
                                    onSelect: {
                                        vm.selectedProject = project
                                        vm.selectedFeature = feature
                                        withAnimation(.spring(duration: 0.2)) {
                                            if expandedFeatures.contains(feature.id) {
                                                expandedFeatures.remove(feature.id)
                                            } else {
                                                expandedFeatures.insert(feature.id)
                                            }
                                        }
                                    },
                                    onRename: { name in Task { await vm.renameFeature(feature, name: name) } },
                                    onAddEntry: {
                                        vm.selectedProject = project
                                        vm.selectedFeature = feature
                                        vm.showingNewEntryPanel = true
                                    },
                                    onRecolor: { color in Task { await vm.recolorFeature(feature, color: color) } },
                                    onDelete: { Task { await vm.deleteFeature(feature) } },
                                    availableProjects: vm.projects.filter { $0.id != project.id },
                                    onMoveToProject: { dest in Task { await vm.moveFeature(feature, toProject: dest) } }
                                )
                                .dropDestination(for: Entry.self) { entries, _ in
                                    guard let entry = entries.first else { return false }
                                    Task { await vm.moveEntry(entry, toFeature: feature.id) }
                                    return true
                                } isTargeted: { targeted in
                                    dropTargetFeatureId = targeted ? feature.id : nil
                                }

                                if isFeatureExpanded {
                                    ForEach(vm.entries(for: feature)) { entry in
                                        entryRow(entry, indent: 32)
                                    }
                                }
                            }
                        }
                    }

                    // Unorganized section — also a drop target
                    if !vm.unorganizedEntries.isEmpty || isUnorganizedDropTarget {
                        sectionHeader(
                            String(localized: "Unorganized", comment: "Sidebar section header"),
                            isDropTarget: isUnorganizedDropTarget
                        )
                        .dropDestination(for: Entry.self) { entries, _ in
                            guard let entry = entries.first else { return false }
                            Task { await vm.moveEntry(entry, toFeature: nil) }
                            return true
                        } isTargeted: { isUnorganizedDropTarget = $0 }

                        ForEach(vm.unorganizedEntries) { entry in
                            entryRow(entry)
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func entryRow(_ entry: Entry, indent: CGFloat = 0) -> some View {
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
        .padding(.leading, indent)
    }

    @ViewBuilder
    private func sectionHeader(_ title: String, isDropTarget: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isDropTarget ? Color.vaultPrimary : Color.vaultTextFaint)
                .textCase(.uppercase)
            Spacer()
            if isDropTarget {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.vaultPrimary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 2)
        .background(
            isDropTarget
                ? Color.vaultPrimary.opacity(0.08)
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .animation(.easeInOut(duration: 0.15), value: isDropTarget)
    }

    // Wrapper so inlineTextField callers stay unchanged
    @ViewBuilder
    private func inlineTextField(
        text: Binding<String>,
        placeholder: String,
        icon: String,
        indent: CGFloat,
        onCommit: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        InlineTextField(
            text: text,
            placeholder: placeholder,
            icon: icon,
            indent: indent,
            onCommit: onCommit,
            onCancel: onCancel
        )
    }

    @ViewBuilder
    private func emptyState(message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Color.vaultPrimary.opacity(0.3))
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(Color.vaultTextFaint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Import/export bar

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

    private var coffeeButton: some View {
        Link(destination: URL(string: "https://ko-fi.com/raularribasc")!) {
            HStack(spacing: 5) {
                Text("\u{2615}")
                    .font(.system(size: 10))
                Text(String(localized: "Buy me a coffee", comment: "Sidebar support link"))
                    .font(.system(size: 10))
                    .foregroundStyle(isHovered ? Color.yellow : Color.vaultTextFaint)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isHovered ? 0.9 : 0.5)
        .help(String(localized: "Support JSON Vault development", comment: "Coffee tooltip"))
        .onHover { hovering in
            withAnimation(.easeIn(duration: 0.15)) { isHovered = hovering }
        }
    }
}

// MARK: - Inline text field with auto-focus

private struct InlineTextField: View {
    @Binding var text: String
    let placeholder: String
    let icon: String
    let indent: CGFloat
    let onCommit: () -> Void
    let onCancel: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Spacer().frame(width: indent)
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(Color.vaultTextDim)
                .frame(width: 16)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Color.vaultText)
                .focused($focused)
                .onSubmit { onCommit() }
                .onExitCommand { onCancel() }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.vaultPrimary.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.vaultPrimary.opacity(0.4), lineWidth: 1)
                )
        )
        .onAppear { focused = true }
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
                document: vm.documentA,
                isParsing: vm.isParsingA,
                rawMode: vm.rawModeA,
                onRawModeToggle: { vm.rawModeA.toggle() },
                onDelete: { Task { if let e = vm.selectedEntryA { await vm.deleteEntry(e) } } },
                onClose: { vm.closePaneA() },
                highlights: vm.hasPaneB ? (vm.diffResult?.lhs ?? .empty) : .empty,
                diffFocusPath: vm.diffFocus?.change.lhsPath,
                diffFocusID: vm.diffFocus?.id,
                paneRole: .a,
                onDropEntry: { vm.selectEntryA($0) },
                onDropEntryToCompare: vm.hasPaneB ? nil : { vm.selectEntryB($0) }
            )
            .frame(maxWidth: .infinity)

            if vm.hasPaneB {
                Rectangle()
                    .fill(Color.vaultBorder)
                    .frame(width: 1)
                
                PaneView(
                    entry: vm.selectedEntryB,
                    document: vm.documentB,
                    isParsing: vm.isParsingB,
                    rawMode: vm.rawModeB,
                    onRawModeToggle: { vm.rawModeB.toggle() },
                    onDelete: { Task { if let e = vm.selectedEntryB { await vm.deleteEntry(e) } } },
                    onClose: { vm.closePaneB() },
                    highlights: vm.diffResult?.rhs ?? .empty,
                    diffFocusPath: vm.diffFocus?.change.rhsPath,
                    diffFocusID: vm.diffFocus?.id,
                    paneRole: .b,
                    onDropEntry: { vm.selectEntryB($0) },
                    onDropEntryToCompare: nil
                )
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .trailing))
            }
        }
        .background(VisualEffect(material: .underWindowBackground, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .padding(10)
        .background(Color(red: 20 / 255.0, green: 17 / 255.0, blue: 14 / 255.0))
        .animation(.spring(duration: 0.25), value: vm.hasPaneB)
    }
}
