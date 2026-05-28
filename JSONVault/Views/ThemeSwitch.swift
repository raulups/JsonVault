// ThemeSwitch — cycles System / Light / Dark, persists to UserDefaults,
// applies NSApp.appearance, and keeps ThemeManager.shared in sync so the
// SwiftUI palette resolves instantly.
import SwiftUI
import AppKit

// MARK: - ThemeManager (observed by every view that reads the palette)

/// Effectively single-threaded: writes always come from `ThemeMode.apply`
/// which is @MainActor, and reads happen from SwiftUI view bodies which also
/// run on MainActor. Marked `@unchecked Sendable` so Color computed vars can
/// reference `shared.resolved` from the (nominally nonisolated) Color extension
/// scope.
@Observable
final class ThemeManager: @unchecked Sendable {
    static let shared = ThemeManager()

    enum Resolved: Sendable { case light, dark }

    /// The currently-resolved variant. Color tokens in Color+Palette consult
    /// this to pick the right hex at draw time.
    var resolved: Resolved = .dark

    private init() {}

    @MainActor
    func update(for mode: ThemeMode) {
        switch mode {
        case .light: resolved = .light
        case .dark:  resolved = .dark
        case .system:
            let effective = NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) ?? .aqua
            resolved = (effective == .darkAqua) ? .dark : .light
        }
    }
}

// MARK: - ThemeMode (user preference)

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

    @MainActor
    static func apply(_ mode: ThemeMode) {
        switch mode {
        case .system: NSApp.appearance = nil
        case .light:  NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        ThemeManager.shared.update(for: mode)
    }

    @MainActor
    static func restoreSaved() {
        let raw = UserDefaults.standard.string(forKey: udKey) ?? ThemeMode.system.rawValue
        apply(ThemeMode(rawValue: raw) ?? .system)
    }
}

// MARK: - Cycle button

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
