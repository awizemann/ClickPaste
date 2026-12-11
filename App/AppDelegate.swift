import AppKit
import ClickPasteCore

/// Owns the AppKit side of ClickPaste: the triggers, the pointer menu and pasting.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let permission = AccessibilityPermission()
    private let paster = Paster()

    // TEMPORARY: a later slice replaces `SampleLibrary.root` with the loaded library.
    private lazy var menu = PointerMenuPresenter(
        library: { SampleLibrary.root },
        onPick: { [weak self] entry, target in self?.entryPicked(entry, target: target) }
    )
    private lazy var rightClickTap = RightClickTap { [weak self] in self?.menu.show() }
    private lazy var hotKey = HotKeyTrigger { [weak self] in self?.menu.show() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey.register()
        // The tap needs the Accessibility permission; without it, nothing is intercepted.
        permission.whenGranted { [weak self] in
            self?.rightClickTap.install()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        permission.stopWaiting()
        rightClickTap.uninstall()
        hotKey.unregister()
    }

    /// An entry was picked from the pointer menu.
    ///
    /// Hook for later slices: filling `{{blanks}}` goes here, between the pick and the paste
    /// (for example `let finalText = await fillBlanks(in: entry)`), then `paster.paste(finalText, …)`.
    /// For now the body is pasted as stored.
    private func entryPicked(_ entry: Entry, target: PasteTarget) {
        paster.paste(entry.body, into: target)
    }
}
