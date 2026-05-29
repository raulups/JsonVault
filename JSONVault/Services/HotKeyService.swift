// HotKeyService — Carbon `RegisterEventHotKey` for the only TWO truly global
// shortcuts JSON Vault owns: ⌃⌥⌘J (toggle popover) and ⌘⇧L by default
// (auto-paste from clipboard). Every other shortcut in the app is registered
// via SwiftUI's `.keyboardShortcut`, which is local to JSON Vault's focus.
import Carbon.HIToolbox
import AppKit

@Observable
final class HotKeyService: @unchecked Sendable {

    // MARK: - Singleton

    @MainActor static let shared = HotKeyService()

    // MARK: - Callbacks (not observed — they're sinks, not state)

    @ObservationIgnored var onTogglePopover: (() -> Void)?
    @ObservationIgnored var onAutoPaste:    (() -> Void)?

    // MARK: - Observable user preferences

    /// User toggle from Settings: when false, every global hotkey is freed.
    private(set) var globalEnabled: Bool

    /// Modifier set used together with the `L` key for the auto-paste shortcut.
    private(set) var autoPasteCombo: AutoPasteCombo

    enum AutoPasteCombo: String, CaseIterable, Identifiable, Sendable {
        case cmdShift   = "cmd+shift"     // ⌘⇧L (default)
        case altShift   = "alt+shift"     // ⌥⇧L
        case ctrlShift  = "ctrl+shift"    // ⌃⇧L

        static let udKey = "jsonvault.autoPasteCombo"

        var id: String { rawValue }

        var carbonModifiers: UInt32 {
            switch self {
            case .cmdShift:  return UInt32(cmdKey  | shiftKey)
            case .altShift:  return UInt32(optionKey | shiftKey)
            case .ctrlShift: return UInt32(controlKey | shiftKey)
            }
        }

        var displayLabel: String {
            switch self {
            case .cmdShift:  return "⌘⇧L"
            case .altShift:  return "⌥⇧L"
            case .ctrlShift: return "⌃⇧L"
            }
        }
    }

    static let globalEnabledKey = "jsonvault.globalHotkeysEnabled"

    // MARK: - Carbon internals

    private var togglePopoverRef: EventHotKeyRef?
    private var autoPasteRef:    EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    // MARK: - Init

    private init() {
        globalEnabled = (UserDefaults.standard.object(forKey: HotKeyService.globalEnabledKey) as? Bool) ?? true
        let comboRaw = UserDefaults.standard.string(forKey: AutoPasteCombo.udKey) ?? AutoPasteCombo.cmdShift.rawValue
        autoPasteCombo = AutoPasteCombo(rawValue: comboRaw) ?? .cmdShift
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

    func setAutoPasteCombo(_ combo: AutoPasteCombo) {
        guard autoPasteCombo != combo else { return }
        autoPasteCombo = combo
        UserDefaults.standard.set(combo.rawValue, forKey: AutoPasteCombo.udKey)
        guard globalEnabled else { return }
        if let ref = autoPasteRef {
            UnregisterEventHotKey(ref)
            autoPasteRef = nil
        }
        registerAutoPasteHotKey()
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
                    case 2: svc.onAutoPaste?()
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
        registerAutoPasteHotKey()
    }

    private func unregisterAllHotKeys() {
        if let ref = togglePopoverRef { UnregisterEventHotKey(ref); togglePopoverRef = nil }
        if let ref = autoPasteRef    { UnregisterEventHotKey(ref); autoPasteRef = nil }
    }

    private func registerTogglePopoverHotKey() {
        guard togglePopoverRef == nil else { return }
        let sig: OSType = "JVLT".utf8.reduce(0) { ($0 << 8) | OSType($1) }
        RegisterEventHotKey(
            UInt32(kVK_ANSI_J),
            UInt32(cmdKey | optionKey | controlKey),
            EventHotKeyID(signature: sig, id: 1),
            GetApplicationEventTarget(),
            0,
            &togglePopoverRef
        )
    }

    private func registerAutoPasteHotKey() {
        guard autoPasteRef == nil else { return }
        let sig: OSType = "JVAP".utf8.reduce(0) { ($0 << 8) | OSType($1) }
        RegisterEventHotKey(
            UInt32(kVK_ANSI_L),
            autoPasteCombo.carbonModifiers,
            EventHotKeyID(signature: sig, id: 2),
            GetApplicationEventTarget(),
            0,
            &autoPasteRef
        )
    }
}
