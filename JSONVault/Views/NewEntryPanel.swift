

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct NewEntryPanel: View {
    @Bindable var vm: VaultViewModel
    @State private var panelVM = NewEntryPanelViewModel()
    @State private var previewExpanded: Set<String> = []
    @State private var isSaving = false
    @FocusState private var editorFocused: Bool
    @FocusState private var titleFocused: Bool

    // Destination: nil = unorganized, set from vm.selectedFeature on appear
    @State private var destinationFeatureId: UUID? = nil

    var body: some View {
        VStack(spacing: 0) {


            VStack(spacing: 0) {
                panelHeader
                titleAndStatus
                destinationPicker
                editorSection
                previewSection
                bottomBar
            }
            
            .background(VisualEffect(material: .underWindowBackground, blendingMode: .behindWindow))
            
            .clipShape(RoundedRectangle(cornerRadius: 12))
            
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.vaultBorder, lineWidth: 1)
            )
            
        }
        
        .padding(10)
        
        .background(Color(red: 20 / 255.0, green: 17 / 255.0, blue: 14 / 255.0))
        .onChange(of: panelVM.cachedTree?.path) { _, _ in
            if let root = panelVM.cachedTree {
                previewExpanded = JSONTreeBuilder.allContainerPaths(root)
            } else {
                previewExpanded = []
            }
        }
        .onAppear {
            editorFocused = true
            destinationFeatureId = vm.selectedFeature?.id
        }
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            handleFileDrop(providers)
        }
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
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
                DispatchQueue.main.async {
                    panelVM.jsonInput = text
                    if panelVM.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        panelVM.title = url.deletingPathExtension().lastPathComponent
                    }
                }
            }
        }
        return !providers.isEmpty
    }

    // MARK: - Panel header (44px — matches popover titlebar)

    private var panelHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.square.on.square")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.vaultPrimary)
            Text(String(localized: "New Entry", comment: "Panel titlebar"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.vaultText)
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.vaultTextDim)
                    .frame(width: 28, height: 28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(Color.vaultBorder, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.escape, modifiers: [])
            .help(String(localized: "Close (⎋)", comment: "Panel close tooltip"))
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Color.clear)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    // MARK: - Title field + status pill (popover styling)


    private var titleAndStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $panelVM.title, prompt:
                Text(String(localized: "Untitled", comment: "Title placeholder"))
                    .foregroundStyle(Color.vaultTextFaint)
            )
            .focused($titleFocused) 
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color.vaultText)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            
            .background(Color.black.opacity(0.22))
            
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        titleFocused ? Color.vaultPrimary : Color.vaultBorder,
                        lineWidth: titleFocused ? 1.5 : 1
                    )
                    .animation(.easeInOut(duration: 0.15), value: titleFocused)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))

            statusPill
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Destination picker

    @ViewBuilder
    private var destinationPicker: some View {
        if !vm.projects.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.vaultTextDim)
                Text(String(localized: "Save to:", comment: "Destination picker label"))
                    .font(.system(size: 11))
                    .foregroundStyle(Color.vaultTextDim)
                Picker("", selection: $destinationFeatureId) {
                    Text(String(localized: "Unorganized", comment: "Destination picker option"))
                        .tag(UUID?.none)
                    ForEach(vm.projects) { project in
                        let projectFeatures = vm.features(for: project)
                        if !projectFeatures.isEmpty {
                            ForEach(projectFeatures) { feature in
                                Text("\(project.name) / \(feature.name)")
                                    .tag(UUID?.some(feature.id))
                            }
                        }
                    }
                }
                .labelsHidden()
                .font(.system(size: 11))
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(panelVM.statusColor)
                .frame(width: 7, height: 7)
            Text(panelVM.statusMessage)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.leading, 2) 
        .animation(.easeInOut(duration: 0.2), value: panelVM.statusKind)
    }

    // MARK: - TextEditor con anillo de foco (Estética simétrica)

    private var editorSection: some View {
        ZStack(alignment: .topLeading) {
            if panelVM.jsonInput.isEmpty {
                Text(String(localized: "Paste or type JSON…", comment: "Input placeholder"))
                    .foregroundColor(Color.vaultTextFaint)
                    .font(.system(size: 12, design: .monospaced))
                    
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .allowsHitTesting(false)
            }
            
            TextEditor(text: $panelVM.jsonInput)
                .focused($editorFocused)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.vaultText)
                .scrollContentBackground(.hidden)
                .background(.clear)
                .padding(.horizontal, 8) 
                .padding(.vertical, 8)
        }
        .frame(minHeight: 160, maxHeight: .infinity)
        
        .background(Color.black.opacity(0.22))
        
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    editorFocused ? Color.vaultPrimary : Color.vaultBorder,
                    lineWidth: editorFocused ? 1.5 : 1
                )
                .animation(.easeInOut(duration: 0.15), value: editorFocused)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    // MARK: - Preview card (popover styling)

    @ViewBuilder
    private var previewSection: some View {
        VStack(spacing: 0) {
            previewHeader
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
            previewContent
        }
        .background(Color.black.opacity(0.22))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .frame(maxHeight: .infinity)
    }

    private var previewHeader: some View {
        HStack(spacing: 8) {
            Text(String(localized: "PREVIEW", comment: "Preview section label"))
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .kerning(0.8)
                .foregroundStyle(Color.vaultTextFaint)
            Spacer()
            if !panelVM.sizeBadge.isEmpty {
                Text(panelVM.sizeBadge)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.vaultTextFaint)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var previewContent: some View {
        if let tree = panelVM.cachedTree {
            JSONTreeView(
                root: tree,
                diffResult: nil,
                searchQuery: "",
                paneRole: .a,
                expandedPaths: $previewExpanded,
                onCopyValue: { _ in },
                onCopyPath:  { _ in }
            )
        } else {
            emptyPreviewState
        }
    }

    private var emptyPreviewState: some View {
        VStack(spacing: 8) {
            Image(systemName: "curlybraces")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Color.vaultPrimary.opacity(0.3))
            Text(String(localized: "Paste JSON to preview", comment: "Empty preview"))
                .font(.system(size: 11))
                .foregroundStyle(Color.vaultTextDim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    // MARK: - Bottom bar (52px — matches popover bottom bar)

    private var bottomBar: some View {
        HStack(spacing: 10) {
            PanelClearButton(action: { panelVM.clear() })
                .keyboardShortcut("k", modifiers: .command)
                .disabled(isSaving)
            Spacer(minLength: 0)
            if isSaving {
                
                
                VaultActivityLabel(text: String(localized: "Saving…", comment: "Panel saving indicator"))
                    .transition(.opacity)
            } else {
                PanelCopyCleanButton(
                    disabled: panelVM.statusKind != .ok,
                    action: { panelVM.copyToClipboard() }
                )
                Spacer(minLength: 0)
                PanelSaveButton(
                    disabled: panelVM.statusKind != .ok,
                    action: saveTapped
                )
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(Color.clear)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
        .animation(.easeInOut(duration: 0.18), value: isSaving)
    }

    // MARK: - Actions

    private func saveTapped() {
        guard !isSaving else { return }
        isSaving = true
        let fid = destinationFeatureId
        Task {
            if let entry = await panelVM.buildEntry(featureId: fid) {
                await vm.saveNewEntry(entry)
                await MainActor.run {
                    vm.showingNewEntryPanel = false
                    panelVM.clear()
                    isSaving = false
                }
            } else {
                await MainActor.run { isSaving = false }
            }
        }
    }

    private func close() {
        vm.showingNewEntryPanel = false
    }
}

// MARK: - Bottom bar buttons (popover-style)

private struct PanelClearButton: View {
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle")
                Text(String(localized: "Clear", comment: "Bottom bar button"))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(hovered ? Color.vaultRed : Color.vaultTextDim)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

private struct PanelCopyCleanButton: View {
    let disabled: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "doc.on.doc")
                Text(String(localized: "Copy clean", comment: "Bottom bar button"))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(disabled ? Color.vaultTextFaint : Color.vaultPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(
                        disabled
                            ? Color.vaultBorder
                            : (hovered ? Color.vaultPrimary : Color.vaultBorder),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .disabled(disabled)
        .animation(.easeInOut(duration: 0.12), value: hovered)
    }
}

private struct PanelSaveButton: View {
    let disabled: Bool
    let action: () -> Void
    @State private var hovered = false

    private var fillColor: Color {
        if disabled { return Color.vaultTextFaint }
        return hovered ? Color.vaultPrimaryHi : Color.vaultPrimary
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark")
                Text(String(localized: "Save", comment: "Panel save"))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.vaultBgDeep)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(fillColor, in: RoundedRectangle(cornerRadius: 6))
            .opacity(disabled ? 0.6 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovered = $0 }
        .animation(.easeInOut(duration: 0.12), value: hovered)
    }
}
