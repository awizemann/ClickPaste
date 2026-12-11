import AppKit
import SwiftUI

/// Owns the welcome window: made on first open, reused afterwards. Closing it, by Done or the
/// close button, marks the welcome as seen.
@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let permission: AccessibilityPermission
    private let settings: SettingsStore
    private let onOpenLibrary: () -> Void
    private var window: NSWindow?

    init(permission: AccessibilityPermission, settings: SettingsStore, onOpenLibrary: @escaping () -> Void) {
        self.permission = permission
        self.settings = settings
        self.onOpenLibrary = onOpenLibrary
    }

    /// Shows the window in front, activating the app (see `LibraryWindowController.show()`).
    func show() {
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let view = WelcomeView(
            permission: permission,
            settings: settings,
            onOpenLibrary: { [weak self] in self?.onOpenLibrary() },
            onDone: { [weak self] in self?.window?.performClose(nil) }
        )
        let host = NSHostingController(rootView: view)
        // The window takes the height its contents need (it grows or shrinks a little when the
        // permission status changes).
        host.sizingOptions = [.preferredContentSize]
        let window = ClosableWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.title = "Welcome to ClickPaste"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        settings.markWelcomeSeen()
    }
}
