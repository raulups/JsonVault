// DiffBar — Step M. Floating menu-material HUD with diff counts. Looks and
// feels like a native macOS popup/HUD.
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
        .background(VisualEffect(material: .menu, blendingMode: .withinWindow))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.vaultBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: Color.vaultBgDeep.opacity(0.4), radius: 16, x: 0, y: 6)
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
