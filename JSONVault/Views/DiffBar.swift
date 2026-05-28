// DiffBar — Step H. Floating warm-dark card with diff counts.
// .vaultBgElev background, .vaultBorder stroke, cornerRadius 10, drop shadow.
import SwiftUI

struct DiffBar: View {
    let result: DiffResult
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 14) {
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

            ClearDiffButton(action: onClear)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Color.vaultBgElev)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: Color.vaultBgDeep.opacity(0.5), radius: 12, x: 0, y: 4)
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
