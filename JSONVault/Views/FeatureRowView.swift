// Sidebar row for a Feature (folder inside a Project)

import SwiftUI

struct FeatureRowView: View {
    let feature: Feature
    @Binding var isExpanded: Bool
    let isSelected: Bool
    let isDropTarget: Bool
    let onSelect: () -> Void
    let onRename: (String) -> Void
    let onAddEntry: () -> Void
    let onRecolor: (FolderColor) -> Void
    let onDelete: () -> Void
    let availableProjects: [Project]
    let onMoveToProject: (Project) -> Void

    @State private var isHovered = false
    @State private var isRenaming = false
    @State private var renameText = ""

    var body: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: 16)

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

            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 10))
                .foregroundStyle(feature.color.swiftUIColor.opacity(isSelected ? 1.0 : 0.8))
                .frame(width: 18)

            if isRenaming {
                TextField("", text: $renameText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.vaultText)
                    .onSubmit {
                        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { onRename(trimmed) }
                        isRenaming = false
                    }
                    .onExitCommand { isRenaming = false }
                    .onAppear { renameText = feature.name }
            } else {
                Text(feature.name)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? Color.vaultText : Color.vaultTextDim)
                    .lineLimit(1)
                    .onTapGesture(count: 2) {
                        isRenaming = true
                        renameText = feature.name
                    }
                    .onTapGesture { onSelect() }
            }

            Spacer()

            if isHovered && !isRenaming {
                Button { onAddEntry() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.vaultTextDim)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help(String(localized: "Add entry", comment: "Feature row button tooltip"))
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(dropBackground)
        .overlay(dropBorder)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { onSelect() }
        .contextMenu {
            Button(String(localized: "Add Entry", comment: "Feature context menu")) { onAddEntry() }
            Divider()
            Button(String(localized: "Rename", comment: "Feature context menu")) {
                isRenaming = true
                renameText = feature.name
            }
            Menu(String(localized: "Color", comment: "Feature context menu — color submenu")) {
                ForEach(FolderColor.allCases) { fc in
                    Button {
                        onRecolor(fc)
                    } label: {
                        Label {
                            Text(fc.displayName)
                        } icon: {
                            Image(systemName: feature.color == fc ? "checkmark.circle.fill" : "circle.fill")
                                .foregroundStyle(fc.swiftUIColor)
                        }
                    }
                }
            }
            if !availableProjects.isEmpty {
                Menu(String(localized: "Move to Project", comment: "Feature context menu")) {
                    ForEach(availableProjects) { project in
                        Button(project.name) { onMoveToProject(project) }
                    }
                }
            }
            Divider()
            Button(String(localized: "Delete Feature", comment: "Feature context menu"), role: .destructive) {
                onDelete()
            }
        }
    }

    // MARK: - Drop target visuals

    @ViewBuilder
    private var dropBackground: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(
                isDropTarget
                    ? feature.color.swiftUIColor.opacity(0.18)
                    : (isSelected ? feature.color.swiftUIColor.opacity(0.12) : (isHovered ? Color.white.opacity(0.04) : Color.clear))
            )
    }

    @ViewBuilder
    private var dropBorder: some View {
        if isDropTarget {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(feature.color.swiftUIColor.opacity(0.7), lineWidth: 1.5)
        }
    }
}
