// AppDelegate — manages app lifecycle, owns the menu bar controller and vault window
import AppKit
import SwiftUI
import os.log

extension Notification.Name {
    static let openVaultWindowRequested  = Notification.Name("JSONVault.openVaultWindowRequested")
    /// Fired when the global ⌘⇧L hotkey (or whichever combo the user picked)
    /// requests the popover to ingest the clipboard immediately. PopoverViewModel
    /// listens and runs `pasteFromClipboard()` which kicks off the cleaner.
    static let popoverAutoPasteRequested = Notification.Name("JSONVault.popoverAutoPasteRequested")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "AppDelegate")
    var menuBarController: MenuBarController?
    private var vaultWindow: NSWindow?
    private var windowDelegateProxy: VaultWindowDelegateProxy?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("[JSONVault] applicationDidFinishLaunching — activationPolicy=%d", NSApp.activationPolicy().rawValue)
        logger.info("JSON Vault launched")
        ThemeMode.restoreSaved()
        menuBarController = MenuBarController()

        // Wire the two global Carbon hotkeys to their handlers. ⌃⌥⌘J toggles
        // the popover. ⌘⇧L (or whichever combo the user picked in Settings)
        // forces the popover open and triggers an auto-paste of the clipboard.
        let hotKeys = HotKeyService.shared
        hotKeys.onTogglePopover = { [weak self] in
            self?.menuBarController?.togglePopover()
        }
        hotKeys.onAutoPaste = { [weak self] in
            self?.menuBarController?.openPopoverIfNeeded()
            NotificationCenter.default.post(name: .popoverAutoPasteRequested, object: nil)
        }

        NotificationCenter.default.addObserver(
            forName: .openVaultWindowRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            NSLog("[JSONVault] openVaultWindowRequested notification received")
            Task { @MainActor in self?.openVaultWindow() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Vault window

    func openVaultWindow() {
        NSLog("[JSONVault] openVaultWindow() ENTER — current policy=%d", NSApp.activationPolicy().rawValue)

        // Dismiss popover immediately (close, not performClose — which animates and stays on top)
        menuBarController?.closePopoverImmediately()

        // CRITICAL for LSUIElement apps: must switch to .regular activation policy
        // before any window can become key. .accessory apps cannot activate windows.
        if NSApp.activationPolicy() != .regular {
            let ok = NSApp.setActivationPolicy(.regular)
            NSLog("[JSONVault] setActivationPolicy(.regular) returned %@", ok ? "true" : "false")
        }
        NSApp.activate(ignoringOtherApps: true)

        if let window = vaultWindow {
            NSLog("[JSONVault] Reusing existing vault window")
            window.makeKeyAndOrderFront(nil)
            return
        }

        NSLog("[JSONVault] Creating new vault window")
        let controller = NSHostingController(rootView: VaultWindow())
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.title = String(localized: "JSON Vault", comment: "Vault window title")
        // Hide native titlebar so the custom warm-dark one in VaultWindow takes
        // over. Step M: the SwiftUI root paints an NSVisualEffectView background,
        // so the NSWindow itself must be transparent (clear + non-opaque)
        // otherwise it would draw an opaque layer in front of the vibrancy.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .clear
        window.isOpaque = false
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
        NSLog("[JSONVault] Vault window shown — frame=%@ visible=%@",
              NSStringFromRect(window.frame),
              window.isVisible ? "YES" : "NO")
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
