// JSONTreeView — Step H. Warm-dark tree with Step H value semantics:
// keys .vaultGreen, strings .vaultRed, numbers .vaultPurple, bools .vaultCyan,
// null .vaultTextFaint, brackets/punctuation .vaultPrimary. Spring-animated
// disclosure, per-row hover, O(1) diff lookup.
import SwiftUI
import AppKit

struct JSONTreeView: View {
    /// Pre-built tree, owned by VaultViewModel / PopoverViewModel. JSONTreeView
    /// just renders — the heavy `JSONTreeBuilder.build` already ran off-actor.
    let root: JSONNode?
    let diffResult: DiffResult?
    let searchQuery: String
    let onPathCopy: (String) -> Void

    @State private var expandedPaths: Set<String> = []
    @State private var diffIndex: [String: DiffChange.Kind] = [:]

    var body: some View {
        VStack(spacing: 0) {
            if root == nil {
                emptyState
            } else {
                treeScrollView
            }
        }
        // Transparent — let the pane's vibrancy show through.
        .background(Color.clear)
        .onAppear {
            resetExpansion()
            indexDiff()
        }
        .onChange(of: root?.path) { _, _ in resetExpansion() }
        .onChange(of: diffResult) { _, _ in indexDiff() }
        .onChange(of: searchQuery) { _, q in
            if !q.isEmpty { autoExpandForSearch(q) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .vaultTreeExpandAll)) { _ in
            expandAll()
        }
        .onReceive(NotificationCenter.default.publisher(for: .vaultTreeCollapseAll)) { _ in
            expandedPaths.removeAll()
        }
    }

    private var emptyState: some View {
        Text(String(localized: "No JSON to display", comment: "JSONTreeView empty state"))
            .font(.system(size: 11))
            .foregroundStyle(Color.vaultTextFaint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            .padding(.vertical, 6)
        }
    }

    // MARK: - Derived state

    private var visibleNodes: [JSONNode] {
        guard let root else { return [] }
        return JSONTreeBuilder.visibleNodes(roots: [root], expanded: expandedPaths)
    }

    // MARK: - Mutations

    private func resetExpansion() {
        guard let root else {
            expandedPaths = []
            return
        }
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
        guard let root else { return }
        expandedPaths = JSONTreeBuilder.allContainerPaths(root)
    }

    private func autoExpandForSearch(_ query: String) {
        guard let root else { return }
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

// MARK: - Tree node row (per-row hover keeps the tree fast)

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
        .padding(.horizontal, 10)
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
            Text(key).foregroundStyle(Color.vaultGreen)
            Text(":").foregroundStyle(Color.vaultBracket)
            Spacer().frame(width: 4)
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
            Text(a.isEmpty ? "[]" : "[\(a.count)]").foregroundStyle(Color.vaultBracket)
        case .object(let o):
            Text(o.isEmpty ? "{}" : "{\(o.count)}").foregroundStyle(Color.vaultBracket)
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
            // Native tooltip — shows the full URL when the user hovers the
            // link, no custom preview window required.
            .help(s)
        } else {
            Text("\"\(s)\"").foregroundStyle(Color.vaultRed)
        }
    }

    private var copyPathButton: some View {
        // Icon only — no label text. The full JSONPath shows up via the
        // tooltip and via what gets written to the clipboard on click.
        Button(action: onCopyPath) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.vaultPrimary)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(Color.vaultBgCard, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help(node.path)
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
