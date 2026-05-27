// AppDelegate — manages app lifecycle, owns the menu bar controller and vault window
import AppKit
import SwiftUI
import os.log

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "AppDelegate")
    var menuBarController: MenuBarController?
    private var vaultWindow: NSWindow?
    private var hotKeyService: HotKeyService?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.info("JSON Vault launched")
        ThemeMode.restoreSaved()
        menuBarController = MenuBarController()
        hotKeyService = HotKeyService()
        hotKeyService?.onFire = { [weak self] in
            self?.menuBarController?.togglePopover()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Vault window

    func openVaultWindow() {
        // Dismiss popover first — it sits above regular windows and would obscure the vault
        menuBarController?.closePopover()

        if let window = vaultWindow {
            bringWindowToFront(window)
            return
        }
        let controller = NSHostingController(rootView: VaultWindow())
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "JSON Vault", comment: "Vault window title")
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.setContentSize(NSSize(width: 1400, height: 900))
        window.isReleasedWhenClosed = false
        // Show on whatever Space the user is currently on
        window.collectionBehavior = [.managed, .participatesInCycle]
        window.center()
        vaultWindow = window
        bringWindowToFront(window)
    }

    private func bringWindowToFront(_ window: NSWindow) {
        // orderFrontRegardless bypasses activation requirements — works for LSUIElement apps
        // on all macOS versions without relying on the deprecated ignoringOtherApps flag.
        window.orderFrontRegardless()
        window.makeKey()
        NSApp.activate()
    }
}
