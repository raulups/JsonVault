// App entry point — wires SwiftUI lifecycle to AppKit for menu bar control.
// The Settings scene exposes appearance and global-hotkey configuration.
import SwiftUI
import AppKit

@main
struct JSONVaultApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // No default windows — the app lives entirely in the menu bar.
        Settings {
            SettingsView()
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button(String(localized: "Open Vault Window", comment: "Menu command")) {
                    NotificationCenter.default.post(name: .openVaultWindowRequested, object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
    }
}

// MARK: - Settings UI

private struct SettingsView: View {
    @State private var hotKeys = HotKeyService.shared

    var body: some View {
        Form {
            // MARK: Appearance
            Section(String(localized: "Appearance", comment: "Settings section title")) {
                HStack {
                    Text(String(localized: "Theme", comment: "Settings row label"))
                    Spacer()
                    ThemeSwitch()
                }
            }

            // MARK: Keyboard shortcuts
            Section(String(localized: "Keyboard Shortcuts", comment: "Settings section title")) {
                // Master switch
                Toggle(isOn: Binding(
                    get: { hotKeys.globalEnabled },
                    set: { hotKeys.setGlobalEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Enable global hotkeys", comment: "Settings toggle"))
                        Text(String(localized: "When off, JSON Vault releases the system hotkeys.", comment: "Settings toggle hint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // Fixed hotkey — informational
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Open popover", comment: "Settings row label"))
                        Text(String(localized: "Toggles the menu-bar popover from any app.", comment: "Settings row hint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("⌃⌥⌘J")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(hotKeys.globalEnabled ? .primary : .secondary)
                }

                // Configurable auto-paste shortcut
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Auto-paste from clipboard", comment: "Settings row label"))
                        Text(String(localized: "Opens the popover and ingests the clipboard immediately.", comment: "Settings row hint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: Binding(
                        get: { hotKeys.autoPasteCombo },
                        set: { hotKeys.setAutoPasteCombo($0) }
                    )) {
                        ForEach(HotKeyService.AutoPasteCombo.allCases) { combo in
                            Text(combo.displayLabel).tag(combo)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 90)
                    .disabled(!hotKeys.globalEnabled)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 340)
    }
}
