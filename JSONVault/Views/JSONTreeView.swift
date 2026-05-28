// JSONTreeView — collapsible JSON tree. Caches the parsed tree and indexes diffs
// by path so navigation/hover stay O(1) per row even on large JSON.
import SwiftUI
import AppKit

struct JSONTreeView: View {
    let value: JSONValue?
    let diffResult: DiffResult?
    let searchQuery: String
    let onPathCopy: (String) -> Void

    @State private var expandedPaths: Set<String> = []
    @State private var cachedRoot: JSONNode?
    @State private var diffIndex: [String: DiffChange.Kind] = [:]

    var body: some View {
        VStack(spacing: 0) {
            treeToolbar
            Divider()
            if cachedRoot == nil {
                Text(String(localized: "No JSON to display", comment: "JSONTreeView empty state"))
                    .foregroundStyle(Color.vaultTextFaint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                treeScrollView
            }
        }
        .background(Color.vaultBg)
        .onAppear {
            rebuildTree()
            indexDiff()
        }
        .onChange(of: value) { _, _ in rebuildTree() }
        .onChange(of: diffResult) { _, _ in indexDiff() }
        .onChange(of: searchQuery) { _, q in
            if !q.isEmpty { autoExpandForSearch(q) }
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
                ForEach(visibleNodes) { node in
                    TreeNodeRow(
                        node: node,
                        isExpanded: expandedPaths.contains(node.path),
                        searchQuery: searchQuery,
                        diffKind: diffIndex[node.path],
                        onToggle: { toggleExpand(node) },
                        onCopyPath: { onPathCopy(node.path) }
                    )
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Derived state

    private var visibleNodes: [JSONNode] {
        guard let root = cachedRoot else { return [] }
        return JSONTreeBuilder.visibleNodes(roots: [root], expanded: expandedPaths)
    }

    // MARK: - Mutations

    private func rebuildTree() {
        guard let v = value else {
            cachedRoot = nil
            expandedPaths = []
            return
        }
        let root = JSONTreeBuilder.build(value: v)
        cachedRoot = root
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    private func indexDiff() {
        guard let result = diffResult else {
            diffIndex = [:]
            return
        }
        var idx: [String: DiffChange.Kind] = [:]
        idx.reserveCapacity(result.changes.count)
        for c in result.changes { idx[c.path] = c.kind }
        diffIndex = idx
    }

    private func toggleExpand(_ node: JSONNode) {
        if expandedPaths.contains(node.path) {
            expandedPaths.remove(node.path)
        } else {
            expandedPaths.insert(node.path)
        }
    }

    private func expandAll() {
        guard let root = cachedRoot else { return }
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    private func autoExpandForSearch(_ query: String) {
        guard let root = cachedRoot else { return }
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

        visit(root, ancestors: [])
        expandedPaths.formUnion(toExpand)
    }
}

// MARK: - Tree node row (per-row hover state — does NOT re-render the whole tree)

private struct TreeNodeRow: View {
    let node: JSONNode
    let isExpanded: Bool
    let searchQuery: String
    let diffKind: DiffChange.Kind?
    let onToggle: () -> Void
    let onCopyPath: () -> Void

    @State private var isHovered = false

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
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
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
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.vaultTextDim)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(.spring(duration: 0.18), value: isExpanded)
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
                .foregroundStyle(Color.vaultText)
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
            Text(b ? "true" : "false").foregroundStyle(Color.vaultPurple)
        case .integer(let n):
            Text("\(n)").foregroundStyle(Color.vaultCyan)
        case .double(let d):
            Text(d.formatted()).foregroundStyle(Color.vaultCyan)
        case .string(let s):
            stringValueLabel(s)
        case .array(let a):
            Text(a.isEmpty ? "[]" : "[\(a.count)]").foregroundStyle(Color.vaultTextDim)
        case .object(let o):
            Text(o.isEmpty ? "{}" : "{\(o.count)}").foregroundStyle(Color.vaultTextDim)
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
            Text("\"\(s)\"").foregroundStyle(Color.vaultGreen)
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
            case .added:   return Color.vaultGreen.opacity(0.18)
            case .removed: return Color.vaultRed.opacity(0.18)
            case .changed: return Color.vaultPrimary.opacity(0.18)
            }
        }
        if isMatchingSearch { return Color.vaultPrimary.opacity(0.25) }
        if isHovered { return Color.primary.opacity(0.06) }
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
