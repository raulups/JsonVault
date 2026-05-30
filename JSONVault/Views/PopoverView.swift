

import SwiftUI
import UniformTypeIdentifiers

struct PopoverView: View {
    @State private var vm = PopoverViewModel()
    @FocusState private var editorFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            titlebar
            titleAndStatus
            editorSection
            previewSection
            bottomBar
        }
        .frame(width: 460, height: 600)
        .background(VisualEffect(material: .popover, blendingMode: .behindWindow))
        .onAppear { vm.pasteFromClipboard() }
        .onReceive(NotificationCenter.default.publisher(for: .popoverDidShow)) { _ in
            vm.pasteFromClipboard()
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
                    vm.rawInput = text
                    if vm.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        vm.title = url.deletingPathExtension().lastPathComponent
                    }
                }
            }
        }
        return !providers.isEmpty
    }

    // MARK: Titlebar (44px)

    private var titlebar: some View {
        HStack(spacing: 8) {
            Image(systemName: "curlybraces")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.vaultPrimary)
            Text(String(localized: "JSON Vault", comment: "Popover titlebar"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.vaultText)
            Spacer()
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Color.clear)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    // MARK: Title field + status pill

    private var titleAndStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $vm.title, prompt:
                Text(String(localized: "Untitled", comment: "Title placeholder"))
                    .foregroundStyle(Color.vaultTextFaint)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color.vaultText)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.22))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.vaultBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))

            statusPill
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
            Text(statusLabel)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .animation(.easeInOut(duration: 0.2), value: vm.status)
    }

    private var statusColor: Color {
        switch vm.status {
        case .waiting: return Color.vaultTextFaint
        case .valid:   return Color.vaultGreen
        case .cleaned: return Color.vaultPrimary
        case .invalid: return Color.vaultRed
        }
    }

    private var statusLabel: String {
        switch vm.status {
        case .waiting:           return String(localized: "Waiting", comment: "Status")
        case .valid:             return String(localized: "Valid JSON", comment: "Status")
        case .cleaned(let t):
            let name = t.first.map(transformLabel) ?? "cleaned"
            return t.count > 1 ? "\(name) +\(t.count - 1)" : name
        case .invalid(let msg):  return msg
        }
    }

    private func transformLabel(_ t: String) -> String {
        switch t {
        case "stripped_logcat":         return "logcat"
        case "stripped_ios_console":    return "iOS log"
        case "stripped_syslog":         return "syslog"
        case "stripped_docker":         return "docker"
        case "stripped_log_level":      return "level stripped"
        case "extracted_json":          return "extracted"
        case "repaired_quotes":         return "quotes fixed"
        case "removed_trailing_commas": return "commas fixed"
        default:                        return t
        }
    }

    // MARK: TextEditor with focus ring
    
    
    private var editorSection: some View {
        
        
        ZStack(alignment: .topLeading) {
            if vm.rawInput.isEmpty {
                Text(String(localized: "Paste or type JSON…", comment: "Input placeholder"))
                    .foregroundColor(Color.vaultTextFaint)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $vm.rawInput)
                .focused($editorFocused)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.vaultText)
                .scrollContentBackground(.hidden)
                .background(.clear)
                .padding(4)
        }
        .frame(height: 140)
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

    // MARK: Preview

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

            if isStaleTree {
                Text(String(localized: "Last valid", comment: "Stale preview badge"))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.vaultPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.vaultPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 3))
            }

            Spacer()

            sizeBadge
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var sizeBadge: some View {
        if !vm.cleanedJSON.isEmpty {
            Text(sizeLabel(vm.cleanedJSON.utf8.count))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.vaultTextFaint)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        if vm.isCleaning && vm.treeRoot == nil && vm.lastValidTreeRoot == nil {
            VaultLoadingView()
                .frame(height: 80)
        } else if let root = vm.treeRoot ?? vm.lastValidTreeRoot {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(JSONTreeBuilder.visibleNodes(roots: [root], expanded: vm.expandedPaths)) { node in
                        PopoverTreeRow(
                            node: node,
                            isExpanded: vm.expandedPaths.contains(node.path),
                            onToggle: { vm.toggleNode(path: node.path) }
                        )
                    }
                }
                .padding(.vertical, 4)
                .opacity(isStaleTree ? 0.5 : 1.0)
            }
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

    private var isStaleTree: Bool {
        if case .invalid = vm.status, vm.lastValidTreeRoot != nil, vm.treeRoot == nil {
            return true
        }
        return false
    }

    // MARK: Bottom bar (52px)

    private var bottomBar: some View {
        HStack(spacing: 10) {
            ClearButton(action: vm.clear)
                .keyboardShortcut("k", modifiers: .command)
            Spacer(minLength: 0)
            OpenVaultButton()
            Spacer(minLength: 0)
            SaveButton(
                confirmed: vm.saveConfirmed,
                disabled: vm.cleanedJSON.isEmpty,
                action: { Task { await vm.save() } }
            )
            .keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(Color.clear)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.vaultBorder).frame(height: 1)
        }
    }

    // MARK: Helpers

    private func sizeLabel(_ bytes: Int) -> String {
        bytes < 1024 ? "\(bytes) B" : String(format: "%.1f KB", Double(bytes) / 1024)
    }
}

// MARK: - Bottom bar buttons

private struct ClearButton: View {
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

private struct OpenVaultButton: View {
    @State private var hovered = false

    var body: some View {
        Button {
            NSLog("[JSONVault] Popover 'Open Vault' button tapped")
            NotificationCenter.default.post(name: .openVaultWindowRequested, object: nil)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.right.square")
                Text(String(localized: "Open Vault", comment: "Bottom bar button"))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.vaultPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(hovered ? Color.vaultPrimary : Color.vaultBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeInOut(duration: 0.12), value: hovered)
    }
}

private struct SaveButton: View {
    let confirmed: Bool
    let disabled: Bool
    let action: () -> Void
    @State private var hovered = false

    private var saveBackgroundColor: Color {
        if confirmed { return Color.vaultGreen }
        if hovered { return Color.vaultPrimaryHi }
        return Color.vaultPrimary
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: confirmed ? "checkmark.circle.fill" : "checkmark")
                Text(confirmed
                     ? String(localized: "Saved!", comment: "Save confirmation")
                     : String(localized: "Save", comment: "Bottom bar button"))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.vaultBgDeep)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(saveBackgroundColor, in: RoundedRectangle(cornerRadius: 6))
            .opacity(disabled ? 0.4 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovered = $0 }
        .animation(.easeInOut(duration: 0.15), value: confirmed)
        .animation(.easeInOut(duration: 0.12), value: hovered)
    }
}

// MARK: - Popover tree row

private struct PopoverTreeRow: View {
    let node: JSONNode
    let isExpanded: Bool
    let onToggle: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: CGFloat(node.depth) * 14 + 8)
            disclosureView
            Color.clear.frame(width: 3)
            if let key = node.key {
                Text(key).foregroundStyle(Color.vaultGreen)
                Text(": ").foregroundStyle(Color.vaultBracket)
            }
            valueText.lineLimit(1)
            Spacer(minLength: 0)
        }
        .font(.system(size: 11, design: .monospaced))
        .frame(height: 20)
        .padding(.horizontal, 6)
        .background(
            hovered
            ? Color.vaultBgElev
            : Color.clear
        )
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture { if !node.isLeaf { onToggle() } }
    }

    @ViewBuilder
    private var disclosureView: some View {
        if !node.isLeaf {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.vaultTextDim)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .animation(.spring(duration: 0.18), value: isExpanded)
                .frame(width: 12)
        } else {
            Color.clear.frame(width: 12)
        }
    }

    @ViewBuilder
    private var valueText: some View {
        switch node.value {
        case .string(let s):
            Text("\"\(s)\"").foregroundStyle(Color.vaultRed)
        case .integer(let n):
            Text("\(n)").foregroundStyle(Color.vaultPurple)
        case .double(let n):
            let s = n.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.1f", n) : "\(n)"
            Text(s).foregroundStyle(Color.vaultPurple)
        case .bool(let b):
            Text(b ? "true" : "false").foregroundStyle(Color.vaultCyan)
        case .null:
            Text("null").foregroundStyle(Color.vaultTextFaint)
        case .object(let d):
            if isExpanded {
                Text("{").foregroundStyle(Color.vaultBracket)
            } else {
                Text("{ ").foregroundStyle(Color.vaultBracket)
                + Text("\(d.count)").foregroundStyle(Color.vaultPurple)
                + Text(d.count == 1 ? " key }" : " keys }").foregroundStyle(Color.vaultBracket)
            }
        case .array(let a):
            if isExpanded {
                Text("[").foregroundStyle(Color.vaultBracket)
            } else {
                Text("[ ").foregroundStyle(Color.vaultBracket)
                + Text("\(a.count)").foregroundStyle(Color.vaultPurple)
                + Text(a.count == 1 ? " item ]" : " items ]").foregroundStyle(Color.vaultBracket)
            }
        }
    }
}
