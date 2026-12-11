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
    private let blankValues = BlankValuesStore()
    private lazy var fillIn = FillInController(lastValues: blankValues)
    private lazy var libraryWindow = LibraryWindowController(editor: library.editor, blankValues: blankValues)

    private lazy var menu = PointerMenuPresenter(
        library: { [weak self] in self?.library.root ?? Folder(relativePath: "", name: "") },
        recents: { [weak self] in
            guard let self else { return [] }
            return self.recents.entries(in: self.library.root)
        },
        onPick: { [weak self] entry, target in self?.entryPicked(entry, target: target) },
        onOpenLibrary: { [weak self] in self?.openLibrary() }
    )
    private lazy var rightClickTap = RightClickTap { [weak self] in self?.showMenu() }
    private lazy var hotKey = HotKeyTrigger { [weak self] in self?.showMenu() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        library.start()
        updateRecentsInLibraryWindow()
        hotKey.register()
        // The tap needs the Accessibility permission; without it, nothing is intercepted.
        permission.whenGranted { [weak self] in
            self?.rightClickTap.install()
        }
        if UserDefaults.standard.bool(forKey: LibraryWindowController.openAtLaunchKey) {
            openLibrary()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Text still being edited in the library window is written before quitting. If it cannot
        // be written, the user decides whether to quit and lose it.
        if library.editor.flush() { return .terminateNow }
        let reason = library.editor.lastError?.message ?? ""
        library.editor.lastError = nil
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Your latest changes could not be saved"
        alert.informativeText = (reason.isEmpty ? "" : reason + "\n\n")
            + "If you quit now, the unsaved text in the library window will be lost."
        alert.addButton(withTitle: "Don’t Quit")
        alert.addButton(withTitle: "Quit Anyway")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            openLibrary()
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        permission.stopWaiting()
        rightClickTap.uninstall()
        hotKey.unregister()
        library.stop()
    }

    /// Opens the library window (creating it the first time) and brings it to the front.
    func openLibrary() {
        libraryWindow.show()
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
        updateRecentsInLibraryWindow()
        paster.paste(finalText, into: target)
    }

    /// Hands the recently used entries to the library window's model.
    private func updateRecentsInLibraryWindow() {
        library.editor.recentIDs = recents.entries(in: library.root).map(\.id)
    }
}
