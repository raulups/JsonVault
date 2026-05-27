// DiffBar — floating bottom bar showing structural diff counts (added / removed / changed)
import SwiftUI

struct DiffBar: View {
    let result: DiffResult
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            pill(count: result.addedCount,
                 prefix: "+",
                 label: String(localized: "added", comment: "Diff count label"),
                 color: .vaultGreen)
            pill(count: result.removedCount,
                 prefix: "-",
                 label: String(localized: "removed", comment: "Diff count label"),
                 color: .vaultRed)
            pill(count: result.changedCount,
                 prefix: "~",
                 label: String(localized: "changed", comment: "Diff count label"),
                 color: .vaultPrimary)

            Spacer()

            Button(action: onClear) {
                Text(String(localized: "Clear diff", comment: "DiffBar clear button"))
                    .font(.caption)
                    .foregroundStyle(Color.vaultTextDim)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.vaultBgDeep)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.vaultBorder)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private func pill(count: Int, prefix: String, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text("\(prefix)\(count)")
                .fontWeight(.semibold)
            Text(label)
                .foregroundStyle(Color.vaultTextDim)
        }
        .font(.callout)
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color.opacity(0.12), in: Capsule())
    }
}
