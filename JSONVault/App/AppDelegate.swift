// AppDelegate — manages app lifecycle, owns the menu bar controller and vault window
import AppKit
import SwiftUI
import os.log

extension Notification.Name {
    static let openVaultWindowRequested = Notification.Name("JSONVault.openVaultWindowRequested")
    /// Posted after any save path writes a new entry to disk (popover Save,
    /// pasteAndSave context menu, duplicate, import). VaultViewModel listens
    /// and reloads its entry list so open windows always reflect storage.
    static let vaultEntrySaved          = Notification.Name("JSONVault.vaultEntrySaved")
    /// Posted every time the menu-bar popover becomes visible (hotkey, status
    /// item click, context menu). PopoverView listens and re-ingests the
    /// clipboard so a fresh paste is always ready when the user opens it.
    static let popoverDidShow           = Notification.Name("JSONVault.popoverDidShow")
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

        // Two global Carbon hotkeys: ⌘⇧J toggles the menu-bar popover from
        // anywhere; ⌃⌘⇧J opens the main vault window from anywhere.
        let hotKeys = HotKeyService.shared
        hotKeys.onTogglePopover = { [weak self] in
            self?.menuBarController?.togglePopover()
        }
        hotKeys.onOpenVault = { [weak self] in
            self?.openVaultWindow()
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
        // Hide the native titlebar so the custom warm-dark one in VaultWindow
        // takes over, but keep the window backed by an opaque surface so the
        // traffic lights aren't sitting on a transparent void. Internal
        // vibrancy materials (.titlebar, .sidebar, .headerView, etc.) still
        // produce the translucent look between sections.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .vaultBgElev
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
