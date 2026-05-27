// ThemeSwitch — cycles System / Light / Dark, persists to UserDefaults, applies NSApp.appearance
import SwiftUI
import AppKit

enum ThemeMode: String, CaseIterable {
    case system, light, dark

    static let udKey = "jsonvault.theme"

    var next: ThemeMode {
        let all = ThemeMode.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }

    var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max"
        case .dark:   return "moon"
        }
    }

    var helpLabel: String {
        switch self {
        case .system: return String(localized: "System theme — click to switch to Light", comment: "ThemeSwitch tooltip")
        case .light:  return String(localized: "Light theme — click to switch to Dark", comment: "ThemeSwitch tooltip")
        case .dark:   return String(localized: "Dark theme — click to switch to System", comment: "ThemeSwitch tooltip")
        }
    }

    static func apply(_ mode: ThemeMode) {
        switch mode {
        case .system: NSApp.appearance = nil
        case .light:  NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static func restoreSaved() {
        let raw = UserDefaults.standard.string(forKey: udKey) ?? ThemeMode.system.rawValue
        apply(ThemeMode(rawValue: raw) ?? .system)
    }
}

struct ThemeSwitch: View {
    @State private var mode: ThemeMode = {
        let raw = UserDefaults.standard.string(forKey: ThemeMode.udKey) ?? ThemeMode.system.rawValue
        return ThemeMode(rawValue: raw) ?? .system
    }()

    var body: some View {
        Button(action: cycle) {
            Image(systemName: mode.iconName)
        }
        .buttonStyle(.plain)
        .help(mode.helpLabel)
    }

    private func cycle() {
        mode = mode.next
        UserDefaults.standard.set(mode.rawValue, forKey: ThemeMode.udKey)
        ThemeMode.apply(mode)
    }
}
