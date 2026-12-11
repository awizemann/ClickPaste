import AppKit
import ClickPasteCore
import SwiftUI

/// Owns the library window: made on first open, reused afterwards.
@MainActor
final class LibraryWindowController: NSObject, NSWindowDelegate {
    /// User default: open the library window when the app starts (for example from the launch
    /// argument `-OpenLibraryAtLaunch YES`).
    static let openAtLaunchKey = "OpenLibraryAtLaunch"

    private static let frameAutosaveName = "LibraryWindow"
    private static let defaultSize = NSSize(width: 1060, height: 660)

    private let editor: LibraryEditor
    private let blankValues: BlankValuesStore
    private var window: NSWindow?

    /// Whether the library is in iCloud; shown at the foot of the sidebar.
    private let inICloud: Bool

    init(editor: LibraryEditor, blankValues: BlankValuesStore, inICloud: Bool) {
        self.editor = editor
        self.blankValues = blankValues
        self.inICloud = inICloud
    }

    /// Shows the window in front, with keyboard focus.
    ///
    /// ClickPaste is a menu bar app (`LSUIElement`): it is usually not the active app, and a
    /// window ordered front in an inactive app stays behind the active app's windows and gets no
    /// keystrokes. So the app is activated first; the user just chose "Open Library…" in one of
    /// ClickPaste's own menus, which is what lets the system grant the activation.
    func show() {
        let window = window ?? makeWindow()
        self.window = window
        editor.selectFirstEntryIfNeeded()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = LibraryWindow(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        window.title = "ClickPaste Library"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width: 760, height: 440)
        let host = NSHostingController(rootView: LibraryWindowView(editor: editor, blankValues: blankValues, inICloud: inICloud))
        host.sizingOptions = []
        window.contentViewController = host
        window.setContentSize(Self.defaultSize)
        // Restores the saved frame if there is one; otherwise centre the default size.
        if !window.setFrameUsingName(Self.frameAutosaveName) {
            window.center()
        }
        window.setFrameAutosaveName(Self.frameAutosaveName)
        return window
    }

    func windowWillClose(_ notification: Notification) {
        // Nothing typed may be lost when the window goes away.
        window?.makeFirstResponder(nil)
        editor.flush()
    }
}

/// The library window. Handles the standard editing shortcuts itself: as a menu bar app,
/// ClickPaste has no visible Edit menu to route them, so they are sent from here.
private final class LibraryWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        // Undo and redo go straight to the focused view's undo manager (the text editor has its own).
        if key == "z", flags == [.command] || flags == [.command, .shift],
           let undoManager = firstResponder?.undoManager {
            if flags.contains(.shift) {
                if undoManager.canRedo { undoManager.redo() }
            } else if undoManager.canUndo {
                undoManager.undo()
            }
            return true
        }
        if flags == [.command], key == "w" {
            performClose(nil)
            return true
        }
        if let action = FillInPanel.editingAction(for: event), let responder = firstResponder,
           responder.tryToPerform(action, with: self) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
