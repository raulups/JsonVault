// EntryRowView — Step H. Warm-dark sidebar row with hover/selected states,
// 3px left border on selection, mustard star, .vaultText title.
import SwiftUI
import AppKit

struct EntryRowView: View {
    let entry: Entry
    let isSelectedA: Bool
    let isSelectedB: Bool
    let onSelectA: () -> Void
    let onSelectB: () -> Void
    let onToggleStar: () -> Void
    let onRename: (String) -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 0) {
            leftSelectionBar
            HStack(spacing: 8) {
                Button(action: onToggleStar) {
                    Image(systemName: entry.starred ? "star.fill" : "star")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(entry.starred ? Color.vaultPrimary : Color.vaultTextFaint)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.vaultText)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(sizeLabel)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.vaultTextFaint)
                        Text("·").foregroundStyle(Color.vaultTextFaint).font(.system(size: 10))
                        Text(relativeDate)
                            .font(.system(size: 10))
                            .foregroundStyle(Color.vaultTextFaint)
                    }
                }

                Spacer(minLength: 4)

                selectionIndicator
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .background(rowBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(
                    hovered && !isSelectedA && !isSelectedB
                    ? Color.vaultPrimary.opacity(0.20)
                    : Color.clear,
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onSelectB() }
        .onTapGesture(count: 1) { onSelectA() }
        .onHover { hovered = $0 }
        .draggable(entry)
        .contextMenu { contextMenuItems }
    }

    // MARK: - Visuals

    @ViewBuilder
    private var leftSelectionBar: some View {
        if isSelectedA {
            Rectangle().fill(Color.vaultPrimary).frame(width: 3)
        } else if isSelectedB {
            Rectangle().fill(Color.vaultPrimaryLo).frame(width: 1)
        } else {
            Color.clear.frame(width: 3)
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isSelectedA {
            Color.vaultPrimary.opacity(0.08)
        } else if isSelectedB {
            Color.vaultPrimaryLo.opacity(0.06)
        } else if hovered {
            Color.vaultBgElev
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private var selectionIndicator: some View {
        if isSelectedB {
            Circle().fill(Color.vaultPrimaryLo).frame(width: 6, height: 6)
        } else if isSelectedA {
            Circle().fill(Color.vaultPrimary).frame(width: 6, height: 6)
        }
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button(String(localized: "Open", comment: "Context menu")) { onSelectA() }
        Button(String(localized: "Open in Compare", comment: "Context menu")) { onSelectB() }
        Divider()
        Button(String(localized: "Rename…", comment: "Context menu")) { showRenameAlert() }
        Button(entry.starred
               ? String(localized: "Unstar", comment: "Context menu")
               : String(localized: "Star", comment: "Context menu")) { onToggleStar() }
        Button(String(localized: "Duplicate", comment: "Context menu")) { onDuplicate() }
        Divider()
        Button(String(localized: "Delete", comment: "Context menu"), role: .destructive) {
            confirmDelete()
        }
    }

    private func confirmDelete() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Delete entry?", comment: "Delete confirmation title")
        alert.informativeText = String(
            format: String(localized: "\u{201C}%@\u{201D} will be permanently removed from the vault.",
                           comment: "Delete confirmation message"),
            entry.title
        )
        let deleteBtn = alert.addButton(withTitle: String(localized: "Delete", comment: "Delete button"))
        alert.addButton(withTitle: String(localized: "Cancel", comment: "Cancel button"))
        deleteBtn.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        onDelete()
    }

    // MARK: - Helpers

    private var sizeLabel: String {
        let kb = Double(entry.size) / 1024
        return kb < 1 ? "\(entry.size) B" : String(format: "%.1f KB", kb)
    }

    private var relativeDate: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: entry.updatedAt, relativeTo: .now)
    }

    private func showRenameAlert() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename Entry", comment: "Rename alert title")
        alert.addButton(withTitle: String(localized: "Rename", comment: "Rename button"))
        alert.addButton(withTitle: String(localized: "Cancel", comment: "Cancel button"))

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.stringValue = entry.title
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newTitle = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newTitle.isEmpty else { return }
        onRename(newTitle)
    }
}
