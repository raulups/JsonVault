// HotKeyService — global hotkey ⌃⌥⌘J via Carbon RegisterEventHotKey
import Carbon.HIToolbox
import AppKit

final class HotKeyService {
    var onFire: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    init() { install() }

    deinit {
        if let ref = eventHandlerRef { RemoveEventHandler(ref) }
        if let ref = hotKeyRef { UnregisterEventHotKey(ref) }
    }

    private func install() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let ptr = userData else { return OSStatus(eventNotHandledErr) }
                let svc = Unmanaged<HotKeyService>.fromOpaque(ptr).takeUnretainedValue()
                DispatchQueue.main.async { svc.onFire?() }
                return noErr
            },
            1, &eventSpec, selfPtr, &eventHandlerRef
        )
        let sig: OSType = "JVLT".utf8.reduce(0) { ($0 << 8) | OSType($1) }
        RegisterEventHotKey(
            UInt32(kVK_ANSI_J),
            UInt32(cmdKey | optionKey | controlKey),
            EventHotKeyID(signature: sig, id: 1),
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }
}
