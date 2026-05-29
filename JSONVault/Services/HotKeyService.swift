// HotKeyService — Carbon `RegisterEventHotKey` for the only two global
// shortcuts JSON Vault owns:
//   ⌘⇧J  → toggle popover
//   ⌃⌘⇧J → open the vault window
// Every other JSON Vault shortcut is a SwiftUI `.keyboardShortcut`, which is
// scoped to the app's focus.
import Carbon.HIToolbox
import AppKit

@Observable
final class HotKeyService: @unchecked Sendable {

    // MARK: - Singleton

    @MainActor static let shared = HotKeyService()

    // MARK: - Callbacks (not observed — they're sinks, not state)

    @ObservationIgnored var onTogglePopover: (() -> Void)?
    @ObservationIgnored var onOpenVault:    (() -> Void)?

    // MARK: - Observable user preferences

    /// User toggle from Settings: when false, every global hotkey is freed
    /// back to the system.
    private(set) var globalEnabled: Bool

    static let globalEnabledKey = "jsonvault.globalHotkeysEnabled"

    // MARK: - Carbon internals

    private var togglePopoverRef: EventHotKeyRef?
    private var openVaultRef:    EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    // MARK: - Init

    private init() {
        globalEnabled = (UserDefaults.standard.object(forKey: HotKeyService.globalEnabledKey) as? Bool) ?? true
        installEventHandler()
        if globalEnabled { registerAllHotKeys() }
    }

    deinit {
        unregisterAllHotKeys()
        if let ref = eventHandlerRef { RemoveEventHandler(ref) }
    }

    // MARK: - Public API

    func setGlobalEnabled(_ enabled: Bool) {
        guard globalEnabled != enabled else { return }
        globalEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: HotKeyService.globalEnabledKey)
        if enabled { registerAllHotKeys() } else { unregisterAllHotKeys() }
    }

    // MARK: - Carbon plumbing

    private func installEventHandler() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let ptr = userData, let eventRef else { return OSStatus(eventNotHandledErr) }
                let svc = Unmanaged<HotKeyService>.fromOpaque(ptr).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                DispatchQueue.main.async {
                    switch hotKeyID.id {
                    case 1: svc.onTogglePopover?()
                    case 2: svc.onOpenVault?()
                    default: break
                    }
                }
                return noErr
            },
            1, &spec, selfPtr, &eventHandlerRef
        )
    }

    private func registerAllHotKeys() {
        registerTogglePopoverHotKey()
        registerOpenVaultHotKey()
    }

    private func unregisterAllHotKeys() {
        if let ref = togglePopoverRef { UnregisterEventHotKey(ref); togglePopoverRef = nil }
        if let ref = openVaultRef    { UnregisterEventHotKey(ref); openVaultRef = nil }
    }

    /// ⌘⇧J → toggle the menu-bar popover.
    private func registerTogglePopoverHotKey() {
        guard togglePopoverRef == nil else { return }
        let sig: OSType = "JVLT".utf8.reduce(0) { ($0 << 8) | OSType($1) }
        RegisterEventHotKey(
            UInt32(kVK_ANSI_J),
            UInt32(cmdKey | shiftKey),
            EventHotKeyID(signature: sig, id: 1),
            GetApplicationEventTarget(),
            0,
            &togglePopoverRef
        )
    }

    /// ⌃⌘⇧J → open the main vault window.
    private func registerOpenVaultHotKey() {
        guard openVaultRef == nil else { return }
        let sig: OSType = "JVVL".utf8.reduce(0) { ($0 << 8) | OSType($1) }
        RegisterEventHotKey(
            UInt32(kVK_ANSI_J),
            UInt32(cmdKey | shiftKey | controlKey),
            EventHotKeyID(signature: sig, id: 2),
            GetApplicationEventTarget(),
            0,
            &openVaultRef
        )
    }
}
