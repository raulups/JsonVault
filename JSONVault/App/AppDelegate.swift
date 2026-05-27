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
        // LSUIElement apps need activateIgnoringOtherApps to force the window to front
        NSRunningApplication.current.activate(options: .activateIgnoringOtherApps)
        if let window = vaultWindow {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let controller = NSHostingController(rootView: VaultWindow())
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "JSON Vault", comment: "Vault window title")
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.setContentSize(NSSize(width: 1400, height: 900))
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        vaultWindow = window
    }
}
