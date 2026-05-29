// MenuBarController — owns the NSStatusItem and popover
import AppKit
import SwiftUI
import os.log

final class MenuBarController {
    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "MenuBarController")
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var eventMonitor: Any?

    init() {
        setupStatusItem()
        setupPopover()
        setupEventMonitor()
        logger.info("MenuBarController initialised")
    }

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }

        let image = NSImage(systemSymbolName: "curlybraces", accessibilityDescription: "JSON Vault")
        image?.isTemplate = true
        button.image = image
        button.action = #selector(handleButtonClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.target = self
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 460, height: 680)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: PopoverView())
    }

    private func setupEventMonitor() {
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popover.isShown else { return }
            self.closePopover()
        }
    }

    // MARK: - Actions

    @objc private func handleButtonClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        // Notify PopoverView so it can re-ingest the clipboard on every show.
        NotificationCenter.default.post(name: .popoverDidShow, object: nil)
    }

    /// Force-shows the popover (no toggle). Used by the global hotkey path.
    func openPopoverIfNeeded() {
        if !popover.isShown {
            openPopover()
        } else {
            popover.contentViewController?.view.window?.makeKey()
            NotificationCenter.default.post(name: .popoverDidShow, object: nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func closePopover() {
        popover.performClose(nil)
    }

    /// Closes the popover immediately (no animation) — used before opening another window
    /// so the popover doesn't sit on top of it.
    func closePopoverImmediately() {
        if popover.isShown { popover.close() }
    }

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: String(localized: "Open Vault Window", comment: "Context menu"), action: #selector(openVaultWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: String(localized: "Paste & Save from Clipboard", comment: "Context menu"), action: #selector(pasteAndSave), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Settings…", comment: "Context menu"), action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quit JSON Vault", comment: "Context menu"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openVaultWindow() {
        NSLog("[JSONVault] Context menu 'Open Vault Window' clicked")
        NotificationCenter.default.post(name: .openVaultWindowRequested, object: nil)
    }

    @objc private func pasteAndSave() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        let result = JSONCleaner.clean(text)
        guard result.ok, let any = result.value else {
            logger.warning("Clipboard does not contain valid JSON")
            return
        }
        let value = JSONValue.from(any: any)
        let entry = Entry(
            title: String(localized: "Clipboard", comment: "Auto-title for clipboard save"),
            cleaned: result.cleaned,
            rawValue: value
        )
        Task {
            guard let storage = try? VaultStorage() else { return }
            do {
                try await storage.saveEntry(entry)
                logger.info("Saved clipboard entry")
                await MainActor.run {
                    NotificationCenter.default.post(name: .vaultEntrySaved, object: nil)
                }
            } catch {
                logger.error("Clipboard save failed: \(error)")
            }
        }
    }

    @objc private func openSettings() {
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApp.activate()
    }
}
