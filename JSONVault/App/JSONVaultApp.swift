// App entry point — wires SwiftUI lifecycle to AppKit for menu bar control
import SwiftUI

@main
struct JSONVaultApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // No default windows — the app lives entirely in the menu bar.
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button(String(localized: "Open Vault Window", comment: "Menu command")) {
                    (NSApp.delegate as? AppDelegate)?.openVaultWindow()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
    }
}
