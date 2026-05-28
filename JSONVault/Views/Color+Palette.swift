// Color+Palette — single source of truth. Step J adds a full light variant.
//
// Every surface/text/border token resolves at draw time via
// NSColor(name:dynamicProvider:), so when ThemeSwitch updates NSApp.appearance
// the entire UI re-renders into the right palette automatically.
//
// Accents (mustard primary, JSON value colors) are intentionally shared between
// modes — they're designed to work on warm cream AND warm dark.
import SwiftUI
import AppKit

// MARK: - SwiftUI Color tokens

extension Color {
    // Surfaces
    static let vaultBg     = Color.dynamicHex(light: "#FAF7F2", dark: "#14110E")
    static let vaultBgElev = Color.dynamicHex(light: "#F2EDE4", dark: "#1A1612")
    static let vaultBgCard = Color.dynamicHex(light: "#EDE7DC", dark: "#1F1A14")
    static let vaultBgDeep = Color.dynamicHex(light: "#E5DDD0", dark: "#0E0C0A")

    // Text — inverts: cream on dark, near-black on cream
    static let vaultText      = Color.dynamicHex(light: "#1A1612", dark: "#F5EFE1")
    static let vaultTextDim   = Color.dynamicHex(light: "#1A1612", dark: "#F5EFE1", alpha: 0.60)
    static let vaultTextFaint = Color.dynamicHex(light: "#1A1612", dark: "#F5EFE1", alpha: 0.35)

    // Accent (mustard) — same in both modes
    static let vaultPrimary   = Color(hex: "#F2B33D")
    static let vaultPrimaryHi = Color(hex: "#FFD27A")
    static let vaultPrimaryLo = Color(hex: "#C98A1F")

    // JSON value palette — same in both modes
    static let vaultCyan   = Color(hex: "#5DCAFF")
    static let vaultGreen  = Color(hex: "#7BD49B")
    static let vaultRed    = Color(hex: "#E96B4A")
    static let vaultPurple = Color(hex: "#B19BFF")
    static let vaultPink   = Color(hex: "#F2A6CE")

    // Borders — derived from text color at 8% / 16%
    static let vaultBorder   = Color.dynamicHex(light: "#1A1612", dark: "#F5EFE1", alpha: 0.08)
    static let vaultBorderHi = Color.dynamicHex(light: "#1A1612", dark: "#F5EFE1", alpha: 0.16)

    // MARK: Dynamic constructor

    /// Returns a SwiftUI Color backed by a dynamic NSColor that picks the right
    /// hex based on the current NSAppearance at draw time.
    static func dynamicHex(light: String, dark: String, alpha: CGFloat = 1.0) -> Color {
        Color(nsColor: NSColor.vaultDynamic(light: light, dark: dark, alpha: alpha))
    }

    // MARK: Plain hex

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

// MARK: - AppKit (NSColor) bridge

extension NSColor {
    /// Dynamic NSColor for the window background. Resolves to the warm cream
    /// or warm dark surface based on the current effective appearance.
    static let vaultBg: NSColor = vaultDynamic(light: "#FAF7F2", dark: "#14110E")

    /// Builds a dynamic NSColor that switches between two hex values according
    /// to the appearance passed at draw time.
    static func vaultDynamic(light: String, dark: String, alpha: CGFloat = 1.0) -> NSColor {
        NSColor(name: nil) { appearance in
            let resolved = appearance.bestMatch(from: [.aqua, .darkAqua]) ?? .aqua
            let hex = (resolved == .darkAqua) ? dark : light
            return NSColor(vaultHex: hex).withAlphaComponent(alpha)
        }
    }

    convenience init(vaultHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r: CGFloat = CGFloat((int >> 16) & 0xFF) / 255
        let g: CGFloat = CGFloat((int >> 8) & 0xFF) / 255
        let b: CGFloat = CGFloat(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}
