import AppKit
import ClickPasteCore

/// Owns the AppKit side of ClickPaste: the library, the triggers, the pointer menu, the fill-in
/// panel and pasting.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Extra wait after the fill-in panel closes, so keyboard focus is back in the target app
    /// before the paste keystroke goes out (the paster adds its own short wait on top).
    private static let panelCloseDelay: Duration = .milliseconds(30)

    let permission = AccessibilityPermission()
    let library = LibraryModel()
    private let recents = RecentsStore()
    private let paster = Paster()
    private let fillIn = FillInController()

    private lazy var menu = PointerMenuPresenter(
        library: { [weak self] in self?.library.root ?? Folder(relativePath: "", name: "") },
        recents: { [weak self] in
            guard let self else { return [] }
            return self.recents.entries(in: self.library.root)
        },
        onPick: { [weak self] entry, target in self?.entryPicked(entry, target: target) }
    )
    private lazy var rightClickTap = RightClickTap { [weak self] in self?.showMenu() }
    private lazy var hotKey = HotKeyTrigger { [weak self] in self?.showMenu() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        library.start()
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
        library.stop()
    }

    /// Opens the pointer menu, first closing (as cancelled) any fill-in panel still open.
    private func showMenu() {
        fillIn.cancel()
        menu.show()
    }

    /// An entry was picked from the pointer menu: paste it, or ask for its blanks first.
    private func entryPicked(_ entry: Entry, target: PasteTarget) {
        guard !BlankTemplate(entry.body).blanks.isEmpty else {
            insert(entry.body, from: entry, into: target)
            return
        }
        fillIn.show(entry) { [weak self] finalText in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: Self.panelCloseDelay)
                self?.insert(finalText, from: entry, into: target)
            }
        }
    }

    /// Hands the final text to the paster and records the entry as recently used.
    private func insert(_ finalText: String, from entry: Entry, into target: PasteTarget) {
        recents.record(entry)
        paster.paste(finalText, into: target)
    }
}
