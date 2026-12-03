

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
    
    static var vaultCyan: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#0277A8")   
            : Color(hex: "#5DCAFF")
    }

    static var vaultGreen: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#2E7D4F")   
            : Color(hex: "#7BD49B")
    }

    static var vaultRed: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#C0392B")   
            : Color(hex: "#E96B4A")
    }

    static var vaultPurple: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#6B4FBB")   
            : Color(hex: "#B19BFF")
    }

    static let vaultPink   = Color(hex: "#F2A6CE")

    static var vaultOrange: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#C85A00")
            : Color(hex: "#FF8C42")
    }

    static var vaultYellow: Color {
        ThemeManager.shared.resolved == .light
            ? Color(hex: "#A07C00")
            : Color(hex: "#F5D060")
    }

    // MARK: - Brackets / JSON syntax decoration
    
    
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

    
    static let vaultBgElev: NSColor = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(vaultHex: isDark ? "#1A1612" : "#EDE6D8")
    }

    // MARK: JSON syntax (mirrors the SwiftUI palette, resolved per appearance)

    static let jsonKey     = vaultDynamic(light: "#2E7D4F", dark: "#7BD49B")
    static let jsonString  = vaultDynamic(light: "#C0392B", dark: "#E96B4A")
    static let jsonNumber  = vaultDynamic(light: "#6B4FBB", dark: "#B19BFF")
    static let jsonBool    = vaultDynamic(light: "#0277A8", dark: "#5DCAFF")
    static let jsonBracket = vaultDynamic(light: "#B07B1A", dark: "#F2B33D")
    static let vaultText   = vaultDynamic(light: "#1C1713", dark: "#F5EFE1")
    static let vaultTextFaint = vaultDynamic(light: "#1C1713", dark: "#F5EFE1", lightAlpha: 0.45, darkAlpha: 0.40)
    static let vaultPrimary = NSColor(vaultHex: "#F2B33D")

    private static func vaultDynamic(
        light: String, dark: String, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(vaultHex: isDark ? dark : light)
                .withAlphaComponent(isDark ? darkAlpha : lightAlpha)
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
