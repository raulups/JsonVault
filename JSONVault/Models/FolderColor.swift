// 8 color options for Projects and Features

import SwiftUI

enum FolderColor: String, Codable, CaseIterable, Identifiable {
    case gold, red, orange, yellow, green, cyan, purple, pink

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gold:   return String(localized: "Gold",   comment: "Folder color name")
        case .red:    return String(localized: "Red",    comment: "Folder color name")
        case .orange: return String(localized: "Orange", comment: "Folder color name")
        case .yellow: return String(localized: "Yellow", comment: "Folder color name")
        case .green:  return String(localized: "Green",  comment: "Folder color name")
        case .cyan:   return String(localized: "Cyan",   comment: "Folder color name")
        case .purple: return String(localized: "Purple", comment: "Folder color name")
        case .pink:   return String(localized: "Pink",   comment: "Folder color name")
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .gold:   return .vaultPrimary
        case .red:    return .vaultRed
        case .orange: return .vaultOrange
        case .yellow: return .vaultYellow
        case .green:  return .vaultGreen
        case .cyan:   return .vaultCyan
        case .purple: return .vaultPurple
        case .pink:   return .vaultPink
        }
    }
}
