import AppKit
import Carbon.HIToolbox
import ClickPasteCore
import Observation

/// The keyboard shortcut setting: records a new shortcut from the keyboard, checks it, applies it
/// to the hotkey trigger and stores it.
@MainActor
@Observable
final class ShortcutSetting {
    /// Whether the next key combination pressed becomes the shortcut.
    private(set) var isRecording = false
    /// The modifiers held right now while recording, for live feedback.
    private(set) var heldModifiers: HotKeyModifiers = []
    /// A short note under the recorder (why a combination was not accepted), or `nil`.
    private(set) var message: String?

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let trigger: HotKeyTrigger
    @ObservationIgnored private var monitor: Any?

    init(store: SettingsStore, trigger: HotKeyTrigger) {
        self.store = store
        self.trigger = trigger
    }

    /// The current shortcut.
    var hotKey: HotKey { store.hotKey }

    /// Whether the system refused the current shortcut (for example, another app holds it).
    var isUnavailable: Bool { !trigger.isRegistered && !trigger.isSuspended }

    /// Starts recording: the app's own shortcut is switched off meanwhile, and key presses in the
    /// app go to the recorder.
    func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        heldModifiers = []
        message = nil
        trigger.suspend()
        // Local monitors run on the main thread, in the app's event dispatch. Returning `nil`
        // swallows the event, so a recorded combination never reaches a window or menu.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self, self.isRecording else { return event }
            return self.handle(event) ? nil : event
        }
    }

    /// Stops recording without changing the shortcut.
    func cancelRecording() {
        guard isRecording else { return }
        stopRecording()
    }

    /// Puts back Control + Option + V.
    func reset() {
        if isRecording { stopRecording() }
        apply(.default)
    }

    /// - Returns: Whether the event was used by the recorder (and must be swallowed).
    private func handle(_ event: NSEvent) -> Bool {
        switch event.type {
        case .flagsChanged:
            let nowHeld = HotKeyModifiers(event.modifierFlags)
            if nowHeld.isEmpty, !heldModifiers.isEmpty {
                // Modifiers were pressed and let go without a key: say what is missing.
                message = HotKey(keyCode: event.keyCode, modifiers: []).problem?.message
            }
            heldModifiers = nowHeld
            return true
        case .keyDown:
            if Int(event.keyCode) == kVK_Escape {
                stopRecording()
                return true
            }
            let candidate = HotKey(event: event)
            if let problem = candidate.problem {
                // Stay in recording mode so the user can try again straight away.
                message = problem.message
                return true
            }
            stopRecording()
            apply(candidate)
            return true
        default:
            return false
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        isRecording = false
        heldModifiers = []
        trigger.resume()
    }

    /// Switches the trigger to `newHotKey` and stores it; if the system refuses it, the previous
    /// shortcut stays registered and a note says so.
    private func apply(_ newHotKey: HotKey) {
        if trigger.change(to: newHotKey) {
            store.setHotKey(newHotKey)
            message = nil
        } else {
            message = "\(newHotKey.displayString) is not available. Kept \(store.hotKey.displayString)."
        }
    }
}
