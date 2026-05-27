// Color+Palette — semantic color tokens for the vault warm dark theme
import SwiftUI

extension Color {
    static let vaultBg      = Color(hex: "#14110E")
    static let vaultBgElev  = Color(hex: "#1A1612")
    static let vaultBgCard  = Color(hex: "#1F1A14")
    static let vaultBgDeep  = Color(hex: "#0E0C0A")
    static let vaultText      = Color(hex: "#F5EFE1")
    static let vaultTextDim   = Color(hex: "#F5EFE1").opacity(0.60)
    static let vaultTextFaint = Color(hex: "#F5EFE1").opacity(0.35)
    static let vaultPrimary   = Color(hex: "#F2B33D")
    static let vaultPrimaryHi = Color(hex: "#FFD27A")
    static let vaultPrimaryLo = Color(hex: "#C98A1F")
    static let vaultCyan   = Color(hex: "#5DCAFF")
    static let vaultGreen  = Color(hex: "#7BD49B")
    static let vaultRed    = Color(hex: "#E96B4A")
    static let vaultPurple = Color(hex: "#B19BFF")
    static let vaultPink   = Color(hex: "#F2A6CE")
    static let vaultBorder   = Color(hex: "#F5EFE1").opacity(0.08)
    static let vaultBorderHi = Color(hex: "#F5EFE1").opacity(0.16)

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
