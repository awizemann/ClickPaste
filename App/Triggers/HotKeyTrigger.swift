import Carbon.HIToolbox
import Foundation
import os

/// Opens the pointer menu from a global keyboard shortcut, registered with Carbon's
/// `RegisterEventHotKey` (works without the Accessibility permission).
@MainActor
final class HotKeyTrigger {
    /// A global keyboard shortcut: a virtual key code plus Carbon modifier flags.
    struct Combination: Sendable {
        let keyCode: UInt32
        let carbonModifiers: UInt32
        let displayString: String
    }

    /// The pointer menu shortcut. This is the one place it is defined; a later slice makes it
    /// configurable.
    nonisolated static let combination = Combination(
        keyCode: UInt32(kVK_ANSI_V),
        carbonModifiers: UInt32(controlKey | optionKey),
        displayString: "⌃⌥V"
    )

    private static let signature: OSType = 0x434C_5050 // 'CLPP'

    private let onTrigger: @MainActor () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let logger = Logger(subsystem: "com.wizemann.ClickPaste", category: "Triggers")

    /// - Parameter onTrigger: Called on the main actor, after the Carbon handler has returned,
    ///   each time the shortcut is pressed.
    init(onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
    }

    /// Installs the Carbon handler and registers the shortcut. Does nothing if already registered.
    func register() {
        guard hotKeyRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The C handler cannot capture context, so `self` travels through `userData`, unretained:
        // `unregister()` removes the handler before this object can go away (the app delegate owns
        // it for the app's lifetime and unregisters it on quit).
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let handlerStatus = InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, userData, &handlerRef)
        guard handlerStatus == noErr else {
            logger.error("Could not install the hotkey handler (\(handlerStatus))")
            return
        }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let combination = Self.combination
        let status = RegisterEventHotKey(combination.keyCode, combination.carbonModifiers, id,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        if status == noErr {
            logger.notice("Hotkey \(combination.displayString, privacy: .public) registered")
        } else {
            logger.error("Could not register hotkey \(combination.displayString, privacy: .public) (\(status))")
            hotKeyRef = nil
        }
    }

    /// Unregisters the shortcut and removes the handler. Safe to call more than once.
    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
        hotKeyRef = nil
        handlerRef = nil
    }

    fileprivate func hotKeyPressed() {
        // Return to Carbon first; the menu runs its own tracking loop.
        DispatchQueue.main.async { [onTrigger] in
            onTrigger()
        }
    }
}

/// The Carbon event handler. It cannot capture context; the `HotKeyTrigger` arrives in `userData`.
private func hotKeyHandler(
    _ callRef: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData else { return OSStatus(eventNotHandledErr) }
    let trigger = Unmanaged<HotKeyTrigger>.fromOpaque(userData).takeUnretainedValue()
    // Handlers on the application event target are dispatched by the main event loop, so this
    // always runs on the main thread: asserting main-actor isolation is sound.
    MainActor.assumeIsolated {
        trigger.hotKeyPressed()
    }
    return noErr
}
