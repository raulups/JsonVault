// App entry point — wires SwiftUI lifecycle to AppKit for menu bar control
import SwiftUI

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

private struct SettingsView: View {
    var body: some View {
        Form {
            Section {
                HStack {
                    Text(String(localized: "Appearance", comment: "Settings row"))
                    Spacer()
                    ThemeSwitch()
                }
            }
            Section {
                HStack {
                    Text(String(localized: "Global Hotkey", comment: "Settings row"))
                    Spacer()
                    Text("⌃⌥⌘J")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 340, height: 180)
    }
}
