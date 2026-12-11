import AppKit
import ClickPasteCore

/// Owns the AppKit side of ClickPaste: the library, the triggers, the pointer menu, the fill-in
/// panel, pasting, and the Settings and welcome windows.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Extra wait after the fill-in panel closes, so keyboard focus is back in the target app
    /// before the paste keystroke goes out (the paster adds its own short wait on top).
    private static let panelCloseDelay: Duration = .milliseconds(30)

    let permission = AccessibilityPermission()
    let settings = SettingsStore()
    let library = LibraryModel()
    private let recents = RecentsStore()
    private let loginItem = LoginItem()
    let updater = AppUpdater()
    private let refusedNotice = RefusedPasteNotice()
    private lazy var paster = Paster { [weak self] reason in self?.pasteRefused(reason) }
    private let blankValues = BlankValuesStore()
    private lazy var fillIn = FillInController(lastValues: blankValues)
    private lazy var libraryWindow = LibraryWindowController(editor: library.editor, blankValues: blankValues, inICloud: library.isInICloud)

    private lazy var menu = PointerMenuPresenter(
        library: { [weak self] in self?.library.root ?? Folder(relativePath: "", name: "") },
        recents: { [weak self] in
            guard let self else { return [] }
            return self.recents.entries(in: self.library.root)
        },
        onPick: { [weak self] entry, target in self?.entryPicked(entry, target: target) },
        onOpenLibrary: { [weak self] in self?.openLibrary() },
        onOpenSettings: { [weak self] in self?.openSettings() }
    )
    private lazy var rightClickTap = RightClickTap { [weak self] in self?.showMenu() }
    private lazy var hotKey = HotKeyTrigger(hotKey: settings.hotKey) { [weak self] in self?.showMenu() }
    private lazy var shortcut = ShortcutSetting(store: settings, trigger: hotKey)
    private lazy var settingsWindow = SettingsWindowController(shortcut: shortcut, showsUpdates: updater.isAvailable) { [unowned self] in
        SettingsView(
            store: settings,
            shortcut: shortcut,
            loginItem: loginItem,
            updater: updater,
            permission: permission,
            libraryPlacement: library.placement,
            onRightClickTriggerChanged: { [weak self] in self?.updateRightClickTap() },
            onShowLibraryInFinder: { [weak self] in self?.library.showInFinder() }
        )
    }
    private lazy var welcomeWindow = WelcomeWindowController(permission: permission, settings: settings) { [weak self] in
        self?.openLibrary()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        library.start()
        updateRecentsInLibraryWindow()
        hotKey.register()
        // Installs or removes the tap now and whenever the permission changes. Nothing is asked
        // here: the welcome window explains the permission and opens System Settings on request.
        permission.startObserving { [weak self] in
            self?.updateRightClickTap()
        }
        if WelcomePolicy.showsAtLaunch(accessibilityGranted: permission.isGranted,
                                       hasSeenWelcome: settings.hasSeenWelcome,
                                       forced: settings.showWelcomeAtLaunch) {
            welcomeWindow.show()
        }
        if UserDefaults.standard.bool(forKey: LibraryWindowController.openAtLaunchKey) {
            openLibrary()
        }
        if settings.openSettingsAtLaunch {
            openSettings()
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
        permission.stopObserving()
        refusedNotice.dismiss()
        rightClickTap.uninstall()
        hotKey.unregister()
        library.stop()
    }

    /// Opens the library window (creating it the first time) and brings it to the front.
    func openLibrary() {
        libraryWindow.show()
    }

    /// Opens the Settings window (creating it the first time) and brings it to the front.
    func openSettings() {
        settingsWindow.show()
    }

    /// Installs the Option + right-click tap when it is switched on and the permission is
    /// granted; removes it otherwise, so ordinary right-clicks are not even looked at.
    private func updateRightClickTap() {
        if settings.rightClickTriggerEnabled, permission.isGranted {
            rightClickTap.install()
        } else {
            rightClickTap.uninstall()
        }
    }

    /// A paste was refused: say why, near the pointer. When the permission is missing, clicking
    /// the notice opens the Settings window, which shows the way to turn it on.
    private func pasteRefused(_ reason: PasteDecision.Reason) {
        let onClick: (() -> Void)? = reason == .accessibilityNotGranted
            ? { [weak self] in self?.openSettings() }
            : nil
        refusedNotice.show(reason, onClick: onClick)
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
