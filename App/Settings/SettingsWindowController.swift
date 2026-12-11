import AppKit
import SwiftUI

/// Owns the Settings window: made on first open, reused afterwards.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    /// The Updates section (release builds only) needs the extra height.
    private var contentSize: NSSize { NSSize(width: 520, height: showsUpdates ? 590 : 470) }

    private let showsUpdates: Bool

    private let makeContent: () -> SettingsView
    private let shortcut: ShortcutSetting
    private var window: NSWindow?

    /// - Parameters:
    ///   - shortcut: Its recording is cancelled when the window closes or stops being key.
    ///   - showsUpdates: Whether the contents include the Updates section.
    ///   - makeContent: Builds the window's contents the first time it opens.
    init(shortcut: ShortcutSetting, showsUpdates: Bool, makeContent: @escaping () -> SettingsView) {
        self.shortcut = shortcut
        self.showsUpdates = showsUpdates
        self.makeContent = makeContent
    }

    /// Shows the window in front, with keyboard focus. As for the library window, the app is
    /// activated first: ClickPaste is a menu bar app and usually not active.
    func show() {
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = ClosableWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        window.title = "ClickPaste Settings"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let host = NSHostingController(rootView: makeContent().frame(width: contentSize.width, height: contentSize.height))
        host.sizingOptions = []
        window.contentViewController = host
        window.setContentSize(contentSize)
        window.center()
        return window
    }

    func windowDidResignKey(_ notification: Notification) {
        shortcut.cancelRecording()
    }

    func windowWillClose(_ notification: Notification) {
        shortcut.cancelRecording()
    }
}

/// A window that closes on Cmd-W itself: as a menu bar app, ClickPaste has no visible File menu
/// to route the shortcut.
final class ClosableWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.type == .keyDown, flags == [.command], event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
