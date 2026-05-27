// JSONTreeView — collapsible JSON tree with palette colors, search, diff tints, hover copy path
import SwiftUI
import AppKit

struct JSONTreeView: View {
    let value: JSONValue?
    let diffResult: DiffResult?
    let searchQuery: String
    let onPathCopy: (String) -> Void

    @State private var expandedPaths: Set<String> = []
    @State private var hoveredPath: String?

    private var roots: [JSONNode] {
        guard let v = value else { return [] }
        return [JSONTreeBuilder.build(value: v)]
    }

    var body: some View {
        VStack(spacing: 0) {
            treeToolbar
            Divider().background(Color.vaultBorder)
            if roots.isEmpty {
                Text(String(localized: "No JSON to display", comment: "JSONTreeView empty state"))
                    .foregroundStyle(Color.vaultTextFaint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                treeScrollView
            }
        }
        .background(Color.vaultBg)
        .onAppear(perform: expandAll)
        .onChange(of: searchQuery) { _, q in
            if !q.isEmpty { autoExpandForSearch(q) }
        }
        .onChange(of: value) { _, _ in
            expandAll()
        }
    }

    // MARK: - Subviews

    private var treeToolbar: some View {
        HStack(spacing: 4) {
            Button(String(localized: "Expand All", comment: "Tree toolbar button")) { expandAll() }
                .keyboardShortcut("e", modifiers: .option)
            Text("·").foregroundStyle(Color.vaultTextFaint)
            Button(String(localized: "Collapse All", comment: "Tree toolbar button")) { expandedPaths.removeAll() }
                .keyboardShortcut("c", modifiers: .option)
            Spacer()
        }
        .buttonStyle(.plain)
        .font(.caption)
        .foregroundStyle(Color.vaultPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.vaultBgElev)
    }

    private var treeScrollView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(visibleNodes()) { node in
                    TreeNodeRow(
                        node: node,
                        isExpanded: expandedPaths.contains(node.path),
                        isHovered: hoveredPath == node.path,
                        searchQuery: searchQuery,
                        diffKind: diffResult?.changes.first { $0.path == node.path }?.kind,
                        onToggle: { toggleExpand(node) },
                        onCopyPath: { onPathCopy(node.path) },
                        onHover: { hovered in hoveredPath = hovered ? node.path : nil }
                    )
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Helpers

    private func visibleNodes() -> [JSONNode] {
        JSONTreeBuilder.visibleNodes(roots: roots, expanded: expandedPaths)
    }

    private func toggleExpand(_ node: JSONNode) {
        if expandedPaths.contains(node.path) {
            expandedPaths.remove(node.path)
        } else {
            expandedPaths.insert(node.path)
        }
    }

    private func expandAll() {
        expandedPaths = roots.reduce(into: Set()) {
            $0.formUnion(JSONTreeBuilder.allContainerPaths($1))
        }
    }

    private func autoExpandForSearch(_ query: String) {
        let lower = query.lowercased()
        var toExpand = Set<String>()

        func visit(_ node: JSONNode, ancestors: [String]) {
            let keyMatch = node.key?.lowercased().contains(lower) == true
            let valueMatch: Bool
            if case .string(let s) = node.value {
                valueMatch = s.lowercased().contains(lower)
            } else {
                valueMatch = false
            }
            if keyMatch || valueMatch {
                toExpand.formUnion(ancestors)
            }
            for child in node.children {
                visit(child, ancestors: ancestors + [node.path])
            }
        }

        roots.forEach { visit($0, ancestors: []) }
        expandedPaths.formUnion(toExpand)
    }
}

// MARK: - Tree node row

private struct TreeNodeRow: View {
    let node: JSONNode
    let isExpanded: Bool
    let isHovered: Bool
    let searchQuery: String
    let diffKind: DiffChange.Kind?
    let onToggle: () -> Void
    let onCopyPath: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        HStack(spacing: 4) {
            indentation
            disclosureButton
            keyLabel
            valueLabel
            Spacer(minLength: 0)
            if isHovered { copyPathButton }
        }
        .font(.system(.body, design: .monospaced))
        .padding(.vertical, 2)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowBackgroundColor)
        .onHover(perform: onHover)
    }

    // MARK: Row parts

    @ViewBuilder
    private var indentation: some View {
        if node.depth > 0 {
            Spacer().frame(width: CGFloat(node.depth * 16))
        }
    }

    private var disclosureButton: some View {
        Group {
            if !node.isLeaf {
                Button(action: onToggle) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.vaultTextDim)
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 12)
            }
        }
    }

    @ViewBuilder
    private var keyLabel: some View {
        if let key = node.key {
            Text(key)
                .foregroundStyle(Color.vaultGreen)
            Text(": ")
                .foregroundStyle(Color.vaultTextFaint)
        }
    }

    @ViewBuilder
    private var valueLabel: some View {
        switch node.value {
        case .null:
            Text("null").foregroundStyle(Color.vaultTextFaint)
        case .bool(let b):
            Text(b ? "true" : "false").foregroundStyle(Color.vaultCyan)
        case .integer(let n):
            Text("\(n)").foregroundStyle(Color.vaultPurple)
        case .double(let d):
            Text(d.formatted()).foregroundStyle(Color.vaultPurple)
        case .string(let s):
            stringValueLabel(s)
        case .array(let a):
            Text(a.isEmpty ? "[]" : "[\(a.count)]").foregroundStyle(Color.vaultPrimary)
        case .object(let o):
            Text(o.isEmpty ? "{}" : "{\(o.count)}").foregroundStyle(Color.vaultPrimary)
        }
    }

    @ViewBuilder
    private func stringValueLabel(_ s: String) -> some View {
        if (s.hasPrefix("http://") || s.hasPrefix("https://")), let url = URL(string: s) {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                Text("\"\(s)\"")
                    .foregroundStyle(Color.vaultCyan)
                    .underline()
            }
            .buttonStyle(.plain)
        } else {
            Text("\"\(s)\"").foregroundStyle(Color.vaultRed)
        }
    }

    private var copyPathButton: some View {
        Button(action: onCopyPath) {
            HStack(spacing: 3) {
                Image(systemName: "doc.on.doc").font(.caption2)
                Text(node.path).font(.caption2).lineLimit(1)
            }
            .foregroundStyle(Color.vaultPrimary)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 8)
    }

    // MARK: Background

    private var rowBackgroundColor: Color {
        if let kind = diffKind {
            switch kind {
            case .added:   return Color.vaultGreen.opacity(0.12)
            case .removed: return Color.vaultRed.opacity(0.12)
            case .changed: return Color.vaultPrimary.opacity(0.12)
            }
        }
        if isMatchingSearch { return Color.vaultPrimary.opacity(0.25) }
        if isHovered { return Color.vaultBgCard }
        return Color.clear
    }

    private var isMatchingSearch: Bool {
        guard !searchQuery.isEmpty else { return false }
        let lower = searchQuery.lowercased()
        if node.key?.lowercased().contains(lower) == true { return true }
        if case .string(let s) = node.value, s.lowercased().contains(lower) { return true }
        return false
    }
}
