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
        // Close popover when clicking outside it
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

    private func togglePopover() {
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
    }

    private func closePopover() {
        popover.performClose(nil)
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
        Task { @MainActor in (NSApp.delegate as? AppDelegate)?.openVaultWindow() }
    }

    @objc private func pasteAndSave() {
        logger.info("Paste & save (not yet implemented)")
    }

    @objc private func openSettings() {
        logger.info("Open settings (not yet implemented)")
    }
}
