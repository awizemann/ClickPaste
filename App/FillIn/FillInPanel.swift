import AppKit

/// A floating panel that takes typing without activating ClickPaste, so the app the user is
/// working in stays in front (and stays the paste target).
///
/// The `.nonactivatingPanel` style lets the panel become key while another app stays active;
/// a titled panel only becomes key if asked, hence `canBecomeKey`.
final class FillInPanel: NSPanel {
    /// Called when the user presses Esc or otherwise cancels.
    var onCancel: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    /// Standard editing shortcuts. An app normally gets these from the Edit menu in its main
    /// menu, but ClickPaste is never the active app while this panel is up (and as a menu bar
    /// app it has no menu bar of its own), so the main menu cannot be relied on. The window gets
    /// `performKeyEquivalent` first for every key down while it is key, so the shortcuts are
    /// sent down the responder chain from here.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, let action = Self.editingAction(for: event),
           let responder = firstResponder, responder.tryToPerform(action, with: self) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// The editing action for a Cmd shortcut, or `nil` if it is not one.
    static func editingAction(for event: NSEvent) -> Selector? {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return nil }
        switch (flags, key) {
        case ([.command], "x"): return #selector(NSText.cut(_:))
        case ([.command], "c"): return #selector(NSText.copy(_:))
        case ([.command], "v"): return #selector(NSText.paste(_:))
        case ([.command], "a"): return #selector(NSText.selectAll(_:))
        case ([.command], "z"): return Selector(("undo:"))
        case ([.command, .shift], "z"): return Selector(("redo:"))
        default: return nil
        }
    }
}
