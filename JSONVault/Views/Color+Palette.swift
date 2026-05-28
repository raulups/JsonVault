// Color+Palette — single source of truth for every color in JSON Vault.
// Step H spec: warm-dark, mustard accent, Raycast/Linear feel. No system
// colors, no hardcoded hex outside this file.
import SwiftUI
import AppKit

// MARK: - NSColor bridge (for AppKit-level surfaces like NSWindow.backgroundColor)

extension NSColor {
    static let vaultBg = NSColor(red: 0x14/255.0, green: 0x11/255.0, blue: 0x0E/255.0, alpha: 1)
}

extension Color {
    // MARK: Surfaces (warm darks)
    static let vaultBg      = Color(hex: "#14110E")
    static let vaultBgElev  = Color(hex: "#1A1612")
    static let vaultBgCard  = Color(hex: "#1F1A14")
    static let vaultBgDeep  = Color(hex: "#0E0C0A")

    // MARK: Text
    static let vaultText      = Color(hex: "#F5EFE1")
    static let vaultTextDim   = Color(hex: "#F5EFE1").opacity(0.60)
    static let vaultTextFaint = Color(hex: "#F5EFE1").opacity(0.35)

    // MARK: Primary (mustard)
    static let vaultPrimary   = Color(hex: "#F2B33D")
    static let vaultPrimaryHi = Color(hex: "#FFD27A")
    static let vaultPrimaryLo = Color(hex: "#C98A1F")

    // MARK: Value palette (used by JSON tree)
    static let vaultCyan   = Color(hex: "#5DCAFF")
    static let vaultGreen  = Color(hex: "#7BD49B")
    static let vaultRed    = Color(hex: "#E96B4A")
    static let vaultPurple = Color(hex: "#B19BFF")
    static let vaultPink   = Color(hex: "#F2A6CE")

    // MARK: Borders
    static let vaultBorder   = Color(hex: "#F5EFE1").opacity(0.08)
    static let vaultBorderHi = Color(hex: "#F5EFE1").opacity(0.16)

    // MARK: Hex parser
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 3:
            r = Double((int >> 8) * 17) / 255
            g = Double((int >> 4 & 0xF) * 17) / 255
            b = Double((int & 0xF) * 17) / 255
        case 6:
            r = Double(int >> 16) / 255
            g = Double(int >> 8 & 0xFF) / 255
            b = Double(int & 0xFF) / 255
        default:
            r = 0; g = 0; b = 0
        }
        self.init(red: r, green: g, blue: b)
    }
}
