// PopoverView — v2 (modern native macOS design)
// To revert: change MenuBarController to use PopoverViewV1 instead of PopoverView
import SwiftUI

// MARK: - V2

struct PopoverView: View {
    @State private var vm = PopoverViewModel()

    var body: some View {
        VStack(spacing: 0) {
            header
            inputCard
            if vm.treeRoot != nil {
                treeCard
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                emptyHint
                    .transition(.opacity)
                Spacer(minLength: 0)
            }
            bottomBar
        }
        .frame(width: 460, height: 680)
        .background(.regularMaterial)
        .animation(.spring(duration: 0.28), value: vm.treeRoot != nil)
        .onAppear { vm.pasteFromClipboard() }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack() {
                Image(systemName: "curlybraces")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)

                TextField(
                    String(localized: "Untitled", comment: "Title field placeholder"),
                    text: $vm.title
                )
                .textFieldStyle(.plain)
                .font(.system(size: 18, weight: .bold))

                Spacer(minLength: 4)
                ThemeSwitch()
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 8)
            }
            .frame(height: 50)
            .background {
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color.primary.opacity(0.04))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
                    }
            }

            statusIndicator
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .background {
            LinearGradient(
                colors: [Color.accentColor.opacity(0.07), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var statusIndicator: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
                .shadow(color: statusColor.opacity(0.7), radius: 4)
            Text(statusLabel)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .animation(.easeInOut(duration: 0.2), value: vm.status)
        .padding(.top, 16)
    }

    private var statusColor: Color {
        switch vm.status {
        case .waiting:          return Color(nsColor: .tertiaryLabelColor)
        case .valid:            return Color(nsColor: .systemGreen)
        case .cleaned:          return Color(nsColor: .systemBlue)
        case .invalid:          return Color(nsColor: .systemRed)
        }
    }

    private var statusLabel: String {
        switch vm.status {
        case .waiting:
            return String(localized: "Waiting", comment: "Status label")
        case .valid:
            return String(localized: "Valid JSON", comment: "Status label")
        case .cleaned(let t):
            let name = t.first.map { transformName($0) } ?? "cleaned"
            return t.count > 1 ? "\(name) +\(t.count - 1)" : name
        case .invalid:
            return String(localized: "Invalid", comment: "Status label")
        }
    }

    private func transformName(_ t: String) -> String {
        switch t {
        case "stripped_logcat":             return "logcat"
        case "stripped_ios_console":        return "iOS log"
        case "stripped_syslog":             return "syslog"
        case "stripped_docker":             return "docker"
        case "stripped_log_level":          return "level stripped"
        case "extracted_json":              return "extracted"
        case "repaired_quotes":             return "quotes fixed"
        case "removed_trailing_commas":     return "commas fixed"
        default:                            return t
        }
    }

    // MARK: Input card

    private var inputCard: some View {
        ZStack(alignment: .topLeading) {
            if vm.rawInput.isEmpty {
                Text(String(localized: "Paste or type JSON…", comment: "Input placeholder"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.quaternary)
                    .padding(.horizontal, 15)
                    .padding(.top, 12)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $vm.rawInput)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
        }
        .frame(height: 120)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(Color.primary.opacity(0.04))
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
                }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    // MARK: Empty hint

    private var emptyHint: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 28, weight: .ultraLight))
                .foregroundStyle(.quaternary)
            VStack(spacing: 4) {
                Text(String(localized: "Paste JSON to get started", comment: "Empty hint"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text(String(localized: "Clipboard is loaded automatically on open", comment: "Empty hint sub"))
                    .font(.system(size: 11))
                    .foregroundStyle(.quaternary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    // MARK: Tree card

    private var treeCard: some View {
        VStack(spacing: 0) {
            treeCardHeader
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(vm.visibleTreeNodes) { node in
                        TreeRowView(
                            node: node,
                            isExpanded: vm.expandedPaths.contains(node.path),
                            onToggle: { vm.toggleNode(path: node.path) }
                        )
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(maxHeight: .infinity)
        }
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.primary.opacity(0.03))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var treeCardHeader: some View {
        HStack(spacing: 7) {
            Image(systemName: "list.bullet.indent")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(String(localized: "STRUCTURE", comment: "Tree section label"))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .kerning(0.6)
            Spacer()
            HStack(spacing: 4) {
                Button {
                    vm.expandAll()
                } label: {
                    Image(systemName: "rectangle.expand.vertical")
                        .font(.system(size: 14))
                }
                Button {
                    vm.collapseAll()
                } label: {
                    Image(systemName: "rectangle.compress.vertical")
                        .font(.system(size: 14))
                }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button {
                vm.clear()
            } label: {
                Label(
                    String(localized: "Clear", comment: "Bottom bar"),
                    systemImage: "xmark.circle"
                )
                .font(.system(size: 13))
            }
            .keyboardShortcut("k", modifiers: .command)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)

            Button {
                NSLog("[JSONVault] Popover 'Open Vault' button tapped")
                NotificationCenter.default.post(name: .openVaultWindowRequested, object: nil)
            } label: {
                Label(
                    String(localized: "Open Vault", comment: "Bottom bar"),
                    systemImage: "arrow.up.right.square"
                )
                .font(.system(size: 13))
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .buttonStyle(.bordered)

            Spacer()

            Button {
                vm.copyClean()
            } label: {
                Label(
                    String(localized: "Copy", comment: "Bottom bar"),
                    systemImage: "doc.on.doc"
                )
                .font(.system(size: 13))
            }
            .buttonStyle(.borderless)
            .disabled(vm.cleanedJSON.isEmpty)

            Divider().frame(height: 18)

            Button {
                Task { await vm.save() }
            } label: {
                Label(
                    vm.saveConfirmed
                        ? String(localized: "Saved!", comment: "Bottom bar save confirmation")
                        : String(localized: "Save", comment: "Bottom bar"),
                    systemImage: vm.saveConfirmed ? "checkmark.circle.fill" : "checkmark"
                )
                .font(.system(size: 13, weight: .semibold))
            }
            .keyboardShortcut(.return, modifiers: .command)
            .buttonStyle(.borderedProminent)
            .disabled(vm.cleanedJSON.isEmpty)
            .tint(vm.saveConfirmed ? .green : .accentColor)
            .animation(.easeInOut(duration: 0.2), value: vm.saveConfirmed)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.bar)
    }
}

// MARK: - V2 Tree Row

private struct TreeRowView: View {
    let node: JSONNode
    let isExpanded: Bool
    let onToggle: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: CGFloat(node.depth) * 18 + 10)

            if !node.isLeaf {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isHovered ? Color.accentColor : Color.secondary.opacity(0.6))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .animation(.spring(duration: 0.2), value: isExpanded)
                    .frame(width: 14)
            } else {
                Color.clear.frame(width: 14)
            }

            Color.clear.frame(width: 3)

            if let key = node.key {
                Text(key)
                    .foregroundStyle(node.key?.hasPrefix("[") == true
                        ? Color.secondary : Color.primary)
                Text(": ")
                    .foregroundStyle(.tertiary)
            }

            valueText.lineLimit(1)

            Spacer(minLength: 0)
        }
        .font(.system(size: 11, design: .monospaced))
        .frame(height: 22)
        .padding(.horizontal, 4)
        .background {
            if isHovered {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.primary.opacity(0.055))
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { if !node.isLeaf { onToggle() } }
        .animation(.easeOut(duration: 0.1), value: isHovered)
    }

    @ViewBuilder
    private var valueText: some View {
        switch node.value {
        case .string(let s):
            Text("\"\(s)\"").foregroundStyle(Color(nsColor: .systemGreen))
        case .integer(let n):
            Text("\(n)").foregroundStyle(Color(nsColor: .systemBlue))
        case .double(let n):
            let s = n.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.1f", n) : "\(n)"
            Text(s).foregroundStyle(Color(nsColor: .systemBlue))
        case .bool(let b):
            Text(b ? "true" : "false").foregroundStyle(Color(nsColor: .systemPurple))
        case .null:
            Text("null").foregroundStyle(.secondary)
        case .object(let d):
            if isExpanded {
                Text("{").foregroundStyle(.tertiary)
            } else {
                Text("{ ").foregroundStyle(.tertiary)
                + Text("\(d.count)").foregroundStyle(Color(nsColor: .systemOrange))
                + Text(d.count == 1 ? " key }" : " keys }").foregroundStyle(.tertiary)
            }
        case .array(let a):
            if isExpanded {
                Text("[").foregroundStyle(.tertiary)
            } else {
                Text("[ ").foregroundStyle(.tertiary)
                + Text("\(a.count)").foregroundStyle(Color(nsColor: .systemOrange))
                + Text(a.count == 1 ? " item ]" : " items ]").foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - V1 (preserved — swap in MenuBarController to revert)

struct PopoverViewV1: View {
    @State private var vm = PopoverViewModel()

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            inputSection
            if vm.treeRoot != nil {
                Divider()
                treeSection
            }
            Divider()
            bottomBar
        }
        .frame(width: 460)
        .background(.regularMaterial)
        .onAppear { vm.pasteFromClipboard() }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            TextField(String(localized: "Title (optional)", comment: "Title field placeholder"), text: $vm.title)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            statusBadges
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var statusBadges: some View {
        switch vm.status {
        case .waiting:
            pill(String(localized: "Waiting", comment: "Status"), .secondary)
        case .valid:
            pill(String(localized: "Valid JSON", comment: "Status"), .green)
        case .cleaned(let transforms):
            HStack(spacing: 4) {
                ForEach(transforms.prefix(3), id: \.self) { pill(v1Label($0), .blue) }
                if transforms.count > 3 { pill("+\(transforms.count - 3)", .blue) }
            }
        case .invalid(let msg):
            pill(msg, .red).lineLimit(1).truncationMode(.tail).frame(maxWidth: 200)
        }
    }

    private func pill(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.13), in: Capsule())
    }

    private func v1Label(_ t: String) -> String {
        switch t {
        case "stripped_logcat": return "logcat"
        case "stripped_ios_console": return "iOS log"
        case "stripped_docker": return "docker"
        case "stripped_log_level": return "level"
        case "extracted_json": return "extracted"
        default: return t
        }
    }

    private var inputSection: some View {
        TextEditor(text: $vm.rawInput)
            .font(.system(size: 12, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(height: 120)
    }

    private var treeSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(String(localized: "JSON", comment: "Tree label")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button(String(localized: "Expand all", comment: "Tree toolbar")) { vm.expandAll() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(.secondary)
                Button(String(localized: "Collapse all", comment: "Tree toolbar")) { vm.collapseAll() }
                    .buttonStyle(.borderless).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(vm.visibleTreeNodes) { node in
                        TreeRowViewV1(
                            node: node,
                            isExpanded: vm.expandedPaths.contains(node.path),
                            onToggle: { vm.toggleNode(path: node.path) }
                        )
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(minHeight: 200, maxHeight: 340)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button(String(localized: "Clear", comment: "Bottom bar")) { vm.clear() }
                .buttonStyle(.borderless).foregroundStyle(.secondary).font(.system(size: 12))
            Spacer()
            Button(String(localized: "Copy Clean", comment: "Bottom bar")) { vm.copyClean() }
                .buttonStyle(.borderless).font(.system(size: 12)).disabled(vm.cleanedJSON.isEmpty)
            Button(String(localized: "Save", comment: "Bottom bar")) { Task { await vm.save() } }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent).font(.system(size: 12)).disabled(vm.cleanedJSON.isEmpty)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

private struct TreeRowViewV1: View {
    let node: JSONNode
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: CGFloat(node.depth) * 16 + 8)
            if !node.isLeaf {
                Button(action: onToggle) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 14)
            }
            Spacer().frame(width: 2)
            if let key = node.key {
                Text(key).font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(node.key?.hasPrefix("[") == true ? Color.secondary : Color.primary)
                Text(": ").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            }
            valueText.font(.system(size: 11, design: .monospaced)).lineLimit(1)
            Spacer()
        }
        .frame(height: 20)
        .contentShape(Rectangle())
        .onTapGesture { if !node.isLeaf { onToggle() } }
    }

    @ViewBuilder
    private var valueText: some View {
        switch node.value {
        case .string(let s): Text("\"\(s)\"").foregroundStyle(Color(red: 0.18, green: 0.6, blue: 0.24))
        case .integer(let n): Text("\(n)").foregroundStyle(Color(red: 0.2, green: 0.4, blue: 0.85))
        case .double(let n):
            Text(n.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.1f", n) : "\(n)")
                .foregroundStyle(Color(red: 0.2, green: 0.4, blue: 0.85))
        case .bool(let b): Text(b ? "true" : "false").foregroundStyle(Color(red: 0.6, green: 0.2, blue: 0.7))
        case .null: Text("null").foregroundStyle(.secondary)
        case .object(let d):
            isExpanded ? Text("{").foregroundStyle(.secondary)
                       : Text("{ \(d.count) \(d.count == 1 ? "key" : "keys") }").foregroundStyle(.secondary)
        case .array(let a):
            isExpanded ? Text("[").foregroundStyle(.secondary)
                       : Text("[ \(a.count) \(a.count == 1 ? "item" : "items") ]").foregroundStyle(.secondary)
        }
    }
}
