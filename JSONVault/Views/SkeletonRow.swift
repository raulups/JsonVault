

import SwiftUI

// MARK: - VaultActivityIndicator (three mustard dots pulsing in sequence)

struct VaultActivityIndicator: View {
    var size: CGFloat = 5
    var spacing: CGFloat = 4
    var tint: Color = Color.vaultPrimary

    @State private var active = false

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(tint)
                    .frame(width: size, height: size)
                    .scaleEffect(active ? 1 : 0.55)
                    .opacity(active ? 1 : 0.35)
                    .animation(
                        .easeInOut(duration: 0.55)
                            .repeatForever()
                            .delay(Double(i) * 0.17),
                        value: active
                    )
            }
        }
        .onAppear { active = true }
        .accessibilityLabel(Text("Loading"))
    }
}


struct VaultActivityLabel: View {
    let text: String
    var tint: Color = Color.vaultPrimary

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.vaultTextDim)
            VaultActivityIndicator(size: 4, spacing: 3, tint: tint)
        }
    }
}
