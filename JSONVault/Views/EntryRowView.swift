// EntryRowView — sidebar row: star, title, size badge, relative date; tap/double-tap/drag/context menu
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

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onToggleStar) {
                Image(systemName: entry.starred ? "star.fill" : "star")
                    .foregroundStyle(entry.starred ? .yellow : .secondary)
                    .font(.caption)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.body)
                    .lineLimit(1)
                    .foregroundStyle(isSelectedA || isSelectedB ? .primary : .primary)

                HStack(spacing: 6) {
                    Text(sizeLabel)
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.secondary.opacity(0.15), in: Capsule())
                    Text(relativeDate)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            selectionIndicator
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onSelectB() }
        .onTapGesture(count: 1) { onSelectA() }
        .draggable(entry)
        .contextMenu {
            Button(String(localized: "Open", comment: "Context menu")) { onSelectA() }
            Button(String(localized: "Open in Compare", comment: "Context menu")) { onSelectB() }
            Divider()
            Button(String(localized: "Rename…", comment: "Context menu")) { showRenameAlert() }
            Button(entry.starred
                   ? String(localized: "Unstar", comment: "Context menu")
                   : String(localized: "Star", comment: "Context menu")) { onToggleStar() }
            Button(String(localized: "Duplicate", comment: "Context menu")) { onDuplicate() }
            Divider()
            Button(String(localized: "Delete", comment: "Context menu"), role: .destructive) { onDelete() }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Sub-views

    @ViewBuilder
    private var selectionIndicator: some View {
        if isSelectedB {
            Circle().fill(Color.vaultPink).frame(width: 8, height: 8)
        } else if isSelectedA {
            Circle().fill(Color.vaultPrimary).frame(width: 8, height: 8)
        }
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
