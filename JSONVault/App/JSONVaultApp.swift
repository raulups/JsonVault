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

                hotkeyRow(
                    label: String(localized: "Open popover", comment: "Settings row label"),
                    hint: String(localized: "Toggles the menu-bar popover from any app.", comment: "Settings row hint"),
                    keys: "⌘⇧J"
                )

                hotkeyRow(
                    label: String(localized: "Open vault", comment: "Settings row label"),
                    hint: String(localized: "Brings the vault window forward from any app.", comment: "Settings row hint"),
                    keys: "⌃⌘⇧J"
                )
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 320)
    }

    private func hotkeyRow(label: String, hint: String, keys: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(keys)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(hotKeys.globalEnabled ? .primary : .secondary)
        }
    }
}
