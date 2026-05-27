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
    private var windowDelegateProxy: VaultWindowDelegateProxy?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.info("JSON Vault launched (activationPolicy=\(NSApp.activationPolicy().rawValue, privacy: .public))")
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
        logger.info("openVaultWindow invoked")

        // Dismiss popover immediately (close, not performClose — which animates and stays on top)
        menuBarController?.closePopoverImmediately()

        // CRITICAL for LSUIElement apps: must switch to .regular activation policy
        // before any window can become key. .accessory apps cannot activate windows.
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
            logger.info("Switched activation policy to .regular")
        }
        NSApp.activate(ignoringOtherApps: true)

        if let window = vaultWindow {
            logger.info("Reusing existing vault window")
            window.makeKeyAndOrderFront(nil)
            return
        }

        logger.info("Creating new vault window")
        let controller = NSHostingController(rootView: VaultWindow())
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.title = String(localized: "JSON Vault", comment: "Vault window title")
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.center()

        // Hook close → revert activation policy back to accessory
        let proxy = VaultWindowDelegateProxy { [weak self] in
            self?.handleVaultWindowClosed()
        }
        window.delegate = proxy
        windowDelegateProxy = proxy

        vaultWindow = window
        window.makeKeyAndOrderFront(nil)
        logger.info("Vault window shown: frame=\(window.frame.debugDescription, privacy: .public) visible=\(window.isVisible, privacy: .public)")
    }

    private func handleVaultWindowClosed() {
        logger.info("Vault window closed — reverting to accessory policy")
        // Revert to menu-bar-only mode when the user closes the vault window
        NSApp.setActivationPolicy(.accessory)
    }
}

// Window-close listener that bridges the AppKit delegate callback into a Swift closure.
private final class VaultWindowDelegateProxy: NSObject, NSWindowDelegate {
    private let onClose: () -> Void
    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    func windowWillClose(_ notification: Notification) { onClose() }
}
