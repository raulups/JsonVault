// Color+Palette — semantic color tokens that adapt to system light/dark mode
import SwiftUI
import AppKit

extension Color {
    // Backgrounds — system colors so the whole UI follows light/dark mode
    static let vaultBg      = Color(nsColor: .windowBackgroundColor)
    static let vaultBgElev  = Color(nsColor: .underPageBackgroundColor)
    static let vaultBgCard  = Color(nsColor: .controlBackgroundColor)
    static let vaultBgDeep  = Color(nsColor: .textBackgroundColor)

    // Text — semantic, auto-adapts
    static let vaultText      = Color.primary
    static let vaultTextDim   = Color.secondary
    static let vaultTextFaint = Color(nsColor: .tertiaryLabelColor)

    // Accent — system accent for consistency with native UI
    static let vaultPrimary   = Color.accentColor
    static let vaultPrimaryHi = Color.accentColor.opacity(0.85)
    static let vaultPrimaryLo = Color.accentColor.opacity(0.5)

    // Semantic colors for JSON values — system colors adapt to mode
    static let vaultCyan   = Color(nsColor: .systemBlue)
    static let vaultGreen  = Color(nsColor: .systemGreen)
    static let vaultRed    = Color(nsColor: .systemRed)
    static let vaultPurple = Color(nsColor: .systemPurple)
    static let vaultPink   = Color(nsColor: .systemPink)

    // Borders — separator color also adapts
    static let vaultBorder   = Color(nsColor: .separatorColor)
    static let vaultBorderHi = Color(nsColor: .gridColor)
}
