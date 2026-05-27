// DiffBar — floating bottom bar showing structural diff counts (added / removed / changed)
import SwiftUI

struct DiffBar: View {
    let result: DiffResult

    var body: some View {
        HStack(spacing: 12) {
            pill(count: result.addedCount, label: String(localized: "added", comment: "Diff count label"), color: .green)
            pill(count: result.removedCount, label: String(localized: "removed", comment: "Diff count label"), color: .red)
            pill(count: result.changedCount, label: String(localized: "changed", comment: "Diff count label"), color: .orange)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    @ViewBuilder
    private func pill(count: Int, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text("\(count)")
                .fontWeight(.semibold)
            Text(label)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color.opacity(0.12), in: Capsule())
    }
}
