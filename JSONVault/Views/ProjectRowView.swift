// Sidebar row for a Project — expandable, shows features inside

import SwiftUI

struct ProjectRowView: View {
    let project: Project
    @Binding var isExpanded: Bool
    let isSelected: Bool
    let onSelect: () -> Void
    let onRename: (String) -> Void
    let onAddFeature: () -> Void
    let onRecolor: (FolderColor) -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @State private var isRenaming = false
    @State private var renameText = ""

    var body: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(.spring(duration: 0.2)) { isExpanded.toggle() }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.vaultTextDim)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)

            Image(systemName: "folder.fill")
                .font(.system(size: 11))
                .foregroundStyle(project.color.swiftUIColor)
                .frame(width: 18)

            if isRenaming {
                TextField("", text: $renameText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.vaultText)
                    .onSubmit {
                        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { onRename(trimmed) }
                        isRenaming = false
                    }
                    .onExitCommand { isRenaming = false }
                    .onAppear { renameText = project.name }
            } else {
                Text(project.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.vaultText : Color.vaultTextDim)
                    .lineLimit(1)
                    .onTapGesture(count: 2) {
                        isRenaming = true
                        renameText = project.name
                    }
                    .onTapGesture { onSelect() }
            }

            Spacer()

            if isHovered && !isRenaming {
                Button { onAddFeature() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.vaultTextDim)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help(String(localized: "Add feature", comment: "Project row button tooltip"))
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? project.color.swiftUIColor.opacity(0.15) : (isHovered ? Color.white.opacity(0.04) : Color.clear))
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { onSelect() }
        .contextMenu {
            Button(String(localized: "Add Feature", comment: "Project context menu")) { onAddFeature() }
            Divider()
            Button(String(localized: "Rename", comment: "Project context menu")) {
                isRenaming = true
                renameText = project.name
            }
            Menu(String(localized: "Color", comment: "Project context menu — color submenu")) {
                ForEach(FolderColor.allCases) { fc in
                    Button {
                        onRecolor(fc)
                    } label: {
                        Label {
                            Text(fc.displayName)
                        } icon: {
                            Image(systemName: project.color == fc ? "checkmark.circle.fill" : "circle.fill")
                                .foregroundStyle(fc.swiftUIColor)
                        }
                    }
                }
            }
            Divider()
            Button(String(localized: "Delete Project", comment: "Project context menu"), role: .destructive) {
                onDelete()
            }
        }
    }
}
