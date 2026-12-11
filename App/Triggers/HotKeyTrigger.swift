import Carbon.HIToolbox
import ClickPasteCore
import Foundation
import Observation
import os

/// Opens the pointer menu from a global keyboard shortcut, registered with Carbon's
/// `RegisterEventHotKey` (works without the Accessibility permission).
@MainActor
@Observable
final class HotKeyTrigger {
    /// The shortcut this trigger is set to (registered unless `isRegistered` says otherwise).
    private(set) var hotKey: HotKey
    /// Whether the system accepted `hotKey`; `false` also while suspended.
    private(set) var isRegistered = false
    /// Whether the shortcut is switched off for now (while the settings window records a new one).
    private(set) var isSuspended = false

    private static let signature: OSType = 0x434C_5050 // 'CLPP'

    @ObservationIgnored private let onTrigger: @MainActor () -> Void
    @ObservationIgnored private var hotKeyRef: EventHotKeyRef?
    @ObservationIgnored private var handlerRef: EventHandlerRef?
    @ObservationIgnored private let logger = Logger(subsystem: "com.clickpaste.app", category: "Triggers")

    /// - Parameters:
    ///   - hotKey: The shortcut to register on `register()`.
    ///   - onTrigger: Called on the main actor, after the Carbon handler has returned, each time
    ///     the shortcut is pressed.
    init(hotKey: HotKey, onTrigger: @escaping @MainActor () -> Void) {
        self.hotKey = hotKey
        self.onTrigger = onTrigger
    }

    /// Installs the Carbon handler and registers the shortcut.
    /// - Returns: Whether the shortcut is registered afterwards.
    @discardableResult
    func register() -> Bool {
        guard installHandlerIfNeeded() else { return false }
        if !isSuspended, hotKeyRef == nil {
            hotKeyRef = registerSystemHotKey(hotKey)
        }
        isRegistered = hotKeyRef != nil
        return isRegistered
    }

    /// Switches to `newHotKey`: the old shortcut is unregistered and the new one registered. If
    /// the system refuses the new one (for example because it is taken), the old one is
    /// registered again and nothing changes.
    /// - Returns: Whether the switch happened.
    func change(to newHotKey: HotKey) -> Bool {
        guard newHotKey != hotKey else { return register() || isSuspended }
        guard installHandlerIfNeeded() else { return false }
        let oldRef = hotKeyRef
        if let oldRef {
            UnregisterEventHotKey(oldRef)
            hotKeyRef = nil
        }
        // A suspended trigger is not registered; test the new shortcut anyway, then let it go
        // again so it stays quiet until `resume()`.
        guard let newRef = registerSystemHotKey(newHotKey) else {
            if oldRef != nil {
                hotKeyRef = registerSystemHotKey(hotKey)
            }
            isRegistered = hotKeyRef != nil
            return false
        }
        hotKey = newHotKey
        if isSuspended {
            UnregisterEventHotKey(newRef)
            hotKeyRef = nil
        } else {
            hotKeyRef = newRef
        }
        isRegistered = hotKeyRef != nil
        return true
    }

    /// Switches the shortcut off until `resume()`, so pressing it does nothing.
    func suspend() {
        guard !isSuspended else { return }
        isSuspended = true
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        hotKeyRef = nil
        isRegistered = false
    }

    /// Switches the shortcut back on after `suspend()`.
    func resume() {
        guard isSuspended else { return }
        isSuspended = false
        register()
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
        isRegistered = false
    }

    private func installHandlerIfNeeded() -> Bool {
        guard handlerRef == nil else { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The C handler cannot capture context, so `self` travels through `userData`, unretained:
        // `unregister()` removes the handler before this object can go away (the app delegate owns
        // it for the app's lifetime and unregisters it on quit).
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, userData, &handlerRef)
        guard status == noErr else {
            logger.error("Could not install the hotkey handler (\(status))")
            handlerRef = nil
            return false
        }
        return true
    }

    /// Registers `hotKey` with the system. Returns `nil` if the system refuses it.
    private func registerSystemHotKey(_ hotKey: HotKey) -> EventHotKeyRef? {
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(hotKey.keyCode), hotKey.modifiers.carbonFlags, id,
                                         GetApplicationEventTarget(), 0, &ref)
        let name = hotKey.displayString
        guard status == noErr, let ref else {
            logger.error("Could not register hotkey \(name, privacy: .public) (\(status))")
            return nil
        }
        logger.notice("Hotkey \(name, privacy: .public) registered")
        return ref
    }

    fileprivate func hotKeyPressed() {
        guard !isSuspended else { return }
        // Return to Carbon first; the menu runs its own tracking loop.
        DispatchQueue.main.async { [onTrigger] in
            onTrigger()
        }
    }
}

extension HotKeyModifiers {
    /// The Carbon modifier flags for `RegisterEventHotKey`.
    var carbonFlags: UInt32 {
        var flags = 0
        if contains(.control) { flags |= controlKey }
        if contains(.option) { flags |= optionKey }
        if contains(.shift) { flags |= shiftKey }
        if contains(.command) { flags |= cmdKey }
        return UInt32(flags)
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
