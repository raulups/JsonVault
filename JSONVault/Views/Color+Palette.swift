// Color+Palette — single source of truth. Step K: every surface/text/border
// and JSON syntax token is a computed `static var` that picks a light or dark
// hex based on ThemeManager.shared.resolved. Since ThemeManager is @Observable
// and SwiftUI evaluates view bodies inside withObservationTracking, any view
// that reads a palette token automatically re-renders when the theme flips.
//
// Brand (vaultPrimary*) and vaultPink stay constant — they were designed to
// work on both warm paper and warm dark.
import SwiftUI
import AppKit

extension Color {
    // MARK: - Surfaces
    static var vaultBg: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#F5F0E8")
            : Color(hex: "#14110E")
    }

    static var vaultBgElev: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#EDE6D8")
            : Color(hex: "#1A1612")
    }

    static var vaultBgCard: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#E8E0CF")
            : Color(hex: "#1F1A14")
    }

    static var vaultBgDeep: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#DDD4C0")
            : Color(hex: "#0E0C0A")
    }

    // MARK: - Text
    static var vaultText: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#1C1713")
            : Color(hex: "#F5EFE1")
    }

    static var vaultTextDim: Color {
        let base = ThemeManager.shared.resolved == .light ? "#1C1713" : "#F5EFE1"
        let alpha = ThemeManager.shared.resolved == .light ? 0.65 : 0.60
        return Color(hex: base).opacity(alpha)
    }

    static var vaultTextFaint: Color {
        let base = ThemeManager.shared.resolved == .light ? "#1C1713" : "#F5EFE1"
        let alpha = ThemeManager.shared.resolved == .light ? 0.40 : 0.35
        return Color(hex: base).opacity(alpha)
    }

    // MARK: - Borders
    static var vaultBorder: Color {
        let base = ThemeManager.shared.resolved == .light ? "#1C1713" : "#F5EFE1"
        let alpha = ThemeManager.shared.resolved == .light ? 0.10 : 0.08
        return Color(hex: base).opacity(alpha)
    }

    static var vaultBorderHi: Color {
        let base = ThemeManager.shared.resolved == .light ? "#1C1713" : "#F5EFE1"
        let alpha = ThemeManager.shared.resolved == .light ? 0.20 : 0.16
        return Color(hex: base).opacity(alpha)
    }

    // MARK: - Brand (mustard — unchanged across modes)
    static let vaultPrimary   = Color(hex: "#F2B33D")
    static let vaultPrimaryHi = Color(hex: "#FFD27A")
    static let vaultPrimaryLo = Color(hex: "#C98A1F")

    // MARK: - JSON value palette
    // Light variants are deeper for proper contrast on warm cream backgrounds.
    static var vaultCyan: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#0277A8")   // deep cyan/teal
            : Color(hex: "#5DCAFF")
    }

    static var vaultGreen: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#2E7D4F")   // darker green
            : Color(hex: "#7BD49B")
    }

    static var vaultRed: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#C0392B")   // deeper red
            : Color(hex: "#E96B4A")
    }

    static var vaultPurple: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#6B4FBB")   // deeper purple
            : Color(hex: "#B19BFF")
    }

    static let vaultPink = Color(hex: "#F2A6CE")

    // MARK: - Brackets / JSON syntax decoration
    // Used for `{`, `}`, `[`, `]`, `,`, `:` — anywhere the bright mustard would
    // be hard to read on warm cream.
    static var vaultBracket: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#B07B1A")
            : Color(hex: "#F2B33D")
    }

    // MARK: - Hex parser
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

// MARK: - AppKit bridge

extension NSColor {
    static let vaultBg: NSColor = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(vaultHex: isDark ? "#14110E" : "#F5F0E8")
    }

    /// Solid window backing used so traffic-light buttons and the resize
    /// chrome don't float over a transparent void. Internal vibrancy layers
    /// (titlebar, sidebar, headerView, underPageBackground, menu) still produce
    /// the translucent look — only the underWindowBackground material is
    /// muted because the window itself is opaque now.
    static let vaultBgElev: NSColor = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(vaultHex: isDark ? "#1A1612" : "#EDE6D8")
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
