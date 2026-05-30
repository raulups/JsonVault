

import SwiftUI
import AppKit

enum PaneRole: Sendable { case a, b }

struct JSONTreeView: View {
    let root: JSONNode?
    let diffResult: DiffResult?
    let searchQuery: String
    let paneRole: PaneRole
    @Binding var expandedPaths: Set<String>
    
    
    let onCopyValue: (JSONNode) -> Void
    
    let onCopyPath:  (String) -> Void

    @State private var diffIndex: [String: DiffChange.Kind] = [:]

    var body: some View {
        VStack(spacing: 0) {
            if root == nil {
                emptyState
            } else {
                treeScrollView
            }
        }
        .background(Color.clear)
        .onAppear { indexDiff() }
        .onChange(of: diffResult) { _, _ in indexDiff() }
        .onChange(of: searchQuery) { _, q in
            if !q.isEmpty { autoExpandForSearch(q) }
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
                        paneRole: paneRole,
                        onToggle: { toggleExpand(node) },
                        onCopyValue: { onCopyValue(node) },
                        onCopyPath: { onCopyPath(node.path) }
                    )
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 6)
        }
    }

    // MARK: - Derived state

    private var visibleNodes: [JSONNode] {
        guard let root else { return [] }
        return JSONTreeBuilder.visibleNodes(roots: [root], expanded: expandedPaths)
    }

    // MARK: - Mutations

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
    let paneRole: PaneRole
    let onToggle: () -> Void
    let onCopyValue: () -> Void
    let onCopyPath: () -> Void

    @State private var isHovered = false
    @State private var isCopied = false
    @State private var isStringExpanded = false

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            indentation
            disclosureButton
            
            
            HStack(alignment: .top, spacing: 4) {
                keyLabel
                valueLabel
                
                Spacer(minLength: 8) 
                
                
                copyValueButton
                    .opacity((isHovered || isCopied) ? 1.0 : 0.0)
                    .animation(.linear(duration: 0.1), value: isHovered)
            }
            .contentShape(Rectangle()) 
            .onTapGesture {
                executeCopyAction()
            }
            
        }
        .font(.system(.body, design: .monospaced))
        .padding(.vertical, 3)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowBackground)
        .clipShape(RoundedRectangle(cornerRadius: 6)) 
        .overlay(alignment: .leading) {
            if paneRole == .b, let kind = diffKind {
                Rectangle()
                    .fill(diffAccentColor(for: kind))
                    .frame(width: 3)
                    .clipShape(RoundedRectangle(cornerRadius: 1.5))
            }
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(String(localized: "Copy value", comment: "Tree row context menu")) { executeCopyAction() }
            Button(String(localized: "Copy path",  comment: "Tree row context menu")) { onCopyPath() }
        }
    }

    // MARK: Row parts

    private var indentation: some View {
        Group {
            if node.depth > 0 {
                Spacer().frame(width: CGFloat(node.depth * 16))
            }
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
            .help(s)
        } else if s.contains("\n") || s.contains("\r") || s.count > 100 {
            if isStringExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\"\(s)\"")
                        .foregroundStyle(Color.vaultRed)
                    
                    Button {
                        withAnimation(.snappy(duration: 0.15)) { isStringExpanded = false }
                    } label: {
                        Text(String(localized: "Ver menos", comment: "Collapse string"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.vaultPrimary)
                            .underline()
                    }
                    .buttonStyle(.plain)
                }
            } else {
                
                let displayParagraph = (s.contains("\n") || s.contains("\r"))
                    ? (s.components(separatedBy: .newlines).first ?? "")
                    : String(s.prefix(85))
                
                HStack(spacing: 6) {
                    Text("\"\(displayParagraph)...\"")
                        .foregroundStyle(Color.vaultRed)
                        .lineLimit(1)
                    
                    Button {
                        withAnimation(.snappy(duration: 0.15)) { isStringExpanded = true }
                    } label: {
                        Text(String(localized: "Ver más", comment: "Expand string"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.vaultPrimary)
                            .underline()
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            Text("\"\(s)\"").foregroundStyle(Color.vaultRed)
        }
    }
    

    private var copyValueButton: some View {
        Image(systemName: "doc.on.doc")
            .font(.system(size: 10, weight: .medium))
            
            .foregroundStyle(isCopied ? Color.vaultGreen : Color.vaultPrimary)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(Color.vaultBgCard, in: RoundedRectangle(cornerRadius: 4))
            .padding(.trailing, 2)
            .help(isCopied ? String(localized: "Copied!", comment: "Tree copy success") : String(localized: "Copy value", comment: "Tree copy tooltip"))
    }

    private func executeCopyAction() {
        onCopyValue()
        
        withAnimation(.snappy(duration: 0.15)) {
            isCopied = true
        }
        
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(.easeInOut(duration: 0.2)) {
                isCopied = false
            }
        }
    }

    // MARK: Background / diff styling

    @ViewBuilder
    private var rowBackground: some View {
        if let kind = diffKind {
            switch paneRole {
            case .a:
                switch kind {
                case .added:   Color.vaultGreen.opacity(0.18)
                case .removed: Color.vaultRed.opacity(0.18)
                case .changed: Color.vaultPrimary.opacity(0.18)
                }
            case .b:
                diffAccentColor(for: kind).opacity(0.10)
            }
        } else if isMatchingSearch {
            Color.vaultPrimary.opacity(0.25)
        } else if isHovered {
            Color.vaultPrimary.opacity(0.06)
        } else {
            Color.clear
        }
    }

    private func diffAccentColor(for kind: DiffChange.Kind) -> Color {
        switch kind {
        case .added:   return Color.vaultGreen
        case .removed: return Color.vaultRed
        case .changed: return Color.vaultPrimary
        }
    }

    private var isMatchingSearch: Bool {
        guard !searchQuery.isEmpty else { return false }
        let lower = searchQuery.lowercased()
        if node.key?.lowercased().contains(lower) == true { return true }
        if case .string(let s) = node.value, s.lowercased().contains(lower) { return true }
        return false
    }
}

// MARK: - JSONValue → copyable string

extension JSONNode {
    
    
    func copyableValueString() -> String {
        switch value {
        case .null:           return "null"
        case .bool(let b):    return b ? "true" : "false"
        case .integer(let n): return String(n)
        case .double(let d):  return d.formatted()
        case .string(let s):  return s
        case .array, .object:
            let any = JSONNode.anyValue(from: value)
            if let data = try? JSONSerialization.data(withJSONObject: any, options: [.prettyPrinted]),
               let str = String(data: data, encoding: .utf8) {
                return str
            }
            return ""
        }
    }

    private static func anyValue(from value: JSONValue) -> Any {
        switch value {
        case .null:            return NSNull()
        case .bool(let b):     return b
        case .integer(let n):  return n
        case .double(let d):   return d
        case .string(let s):   return s
        case .array(let arr):  return arr.map { anyValue(from: $0) }
        case .object(let obj): return obj.mapValues { anyValue(from: $0) }
        }
    }
}
