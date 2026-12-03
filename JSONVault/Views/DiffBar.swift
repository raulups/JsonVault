// Floating compare bar: change counts, previous/next change navigation, clear.

import SwiftUI

struct DiffBar: View {
    let result: DiffResult
    let focusedIndex: Int?
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            if result.isEmpty {
                Label(String(localized: "Identical", comment: "Diff: no differences"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.vaultGreen)
            } else {
                countPill(prefix: "+", count: result.addedCount,
                          label: String(localized: "added", comment: "Diff count label"),
                          color: .vaultGreen)
                countPill(prefix: "-", count: result.removedCount,
                          label: String(localized: "removed", comment: "Diff count label"),
                          color: .vaultRed)
                countPill(prefix: "~", count: result.changedCount,
                          label: String(localized: "changed", comment: "Diff count label"),
                          color: .vaultPrimary)

                Rectangle().fill(Color.vaultBorder).frame(width: 1, height: 16)
                navigation
            }

            Rectangle().fill(Color.vaultBorder).frame(width: 1, height: 16)

            ClearDiffButton(action: onClear)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Color(red: 20 / 255.0, green: 17 / 255.0, blue: 14 / 255.0))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: Color.vaultBgDeep.opacity(0.4), radius: 16, x: 0, y: 6)
    }

    private var navigation: some View {
        HStack(spacing: 6) {
            DiffNavButton(systemName: "chevron.up", action: onPrevious)
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                .help(String(localized: "Previous change (⌥⌘↑)", comment: "Diff nav tooltip"))
            Text(focusedIndex.map { "\($0 + 1)/\(result.changes.count)" } ?? "–/\(result.changes.count)")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.vaultTextDim)
                .frame(minWidth: 44)
            DiffNavButton(systemName: "chevron.down", action: onNext)
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .help(String(localized: "Next change (⌥⌘↓)", comment: "Diff nav tooltip"))
        }
    }

    @ViewBuilder
    private func countPill(prefix: String, count: Int, label: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Text("\(prefix)\(count)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.vaultTextDim)
        }
    }
}

private struct DiffNavButton: View {
    let systemName: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovered ? Color.vaultText : Color.vaultTextDim)
                .frame(width: 22, height: 22)
                .background(hovered ? Color.vaultPrimary.opacity(0.15) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

private struct ClearDiffButton: View {
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(String(localized: "Clear diff", comment: "DiffBar clear button"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hovered ? Color.vaultText : Color.vaultTextDim)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
