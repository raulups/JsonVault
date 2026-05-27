// AppDelegate — manages app lifecycle and owns the MenuBarController
import AppKit
import os.log

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.raul.jsonvault", category: "AppDelegate")
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.info("JSON Vault launched")
        menuBarController = MenuBarController()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
