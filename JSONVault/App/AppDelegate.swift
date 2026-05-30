
import AppKit
import SwiftUI
import os.log

extension Notification.Name {
    static let openVaultWindowRequested = Notification.Name("JSONVault.openVaultWindowRequested")
    
    
    static let vaultEntrySaved          = Notification.Name("JSONVault.vaultEntrySaved")
    
    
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

    func openVaultWindow() {
        NSLog("[JSONVault] openVaultWindow() ENTER — current policy=%d", NSApp.activationPolicy().rawValue)

        menuBarController?.closePopoverImmediately()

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
        let vm = VaultViewModel()
        
        let controller = NSHostingController(rootView: VaultWindow(vm: vm))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1800, height: 1200),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.title = String(localized: "JSON Vault", comment: "Vault window title")
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        
        window.backgroundColor = NSColor(
                    red: 20 / 255.0,
                    green: 17 / 255.0,
                    blue: 14 / 255.0,
                    alpha: 1.0
                )
        window.isOpaque = true
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.center()

        
        let proxy = VaultWindowDelegateProxy { [weak self] in
            self?.handleVaultWindowClosed()
        }
        window.delegate = proxy
        windowDelegateProxy = proxy

        vaultWindow = window
        window.makeKeyAndOrderFront(nil)
    }
    
    private func handleVaultWindowClosed() {
        logger.info("Vault window closed — reverting to accessory policy")
        
        NSApp.setActivationPolicy(.accessory)
    }
}


private final class VaultWindowDelegateProxy: NSObject, NSWindowDelegate {
    private let onClose: () -> Void
    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    func windowWillClose(_ notification: Notification) { onClose() }
}
