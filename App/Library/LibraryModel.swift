import AppKit
import ClickPasteCore
import os

/// The app's view of the library: the current folder tree, kept up to date from disk for the
/// app's lifetime.
///
/// The tree itself lives in ``editor`` (the library window's model), so the pointer menu and the
/// window share one copy of it.
@MainActor
final class LibraryModel {
    /// Where the library folder is, and why; decided once at launch.
    let placement: LibraryPlacement
    /// The library folder.
    var location: URL { placement.url }
    /// Whether the library is in the app's iCloud folder.
    var isInICloud: Bool {
        if case .iCloud = placement { return true }
        return false
    }
    /// Holds the current tree and makes every edit to the library.
    let editor: LibraryEditor
    /// The latest tree read from disk (or written by the library window).
    var root: Folder { editor.root }

    private let store: LibraryStore
    private var watchTask: Task<Void, Never>?
    /// Adoption, downloads and conflicts, when the library is in iCloud.
    private var iCloudMonitor: ICloudLibraryMonitor?
    private let logger = Logger(subsystem: "com.clickpaste.app", category: "Library")

    init(placement: LibraryPlacement = LibraryLocation.resolve()) {
        self.placement = placement
        store = LibraryStore(root: placement.url)
        editor = LibraryEditor(store: store)
    }

    /// Creates and seeds the library on first run, reads it, and starts following changes. For a
    /// library in iCloud it also starts the iCloud monitor, which does any first-time setup in
    /// the background.
    func start() {
        guard watchTask == nil else { return }
        prepareFolder()
        editor.reload()
        watchTask = Task { [store, logger, weak self] in
            for await tree in store.updates() {
                self?.editor.apply(tree)
            }
            logger.error("Stopped following library changes at \(store.root.path, privacy: .public)")
        }
        if case .iCloud = placement {
            let monitor = ICloudLibraryMonitor(
                store: store,
                localLibrary: LibraryLocation.localDefault,
                usesQuery: ICloudContainer.testFolder() == nil
            )
            monitor.start()
            iCloudMonitor = monitor
        }
    }

    func stop() {
        watchTask?.cancel()
        watchTask = nil
        iCloudMonitor?.stop()
        iCloudMonitor = nil
    }

    /// Opens the library folder in Finder.
    func showInFinder() {
        NSWorkspace.shared.open(location)
    }

    /// Local or custom folder: seeds the starter entries only when the folder did not exist at
    /// all; an existing folder, empty or not, is left alone. iCloud folder: only creates it if
    /// missing; whether to seed is decided by the iCloud monitor once it knows what iCloud holds.
    private func prepareFolder() {
        if case .iCloud = placement {
            do {
                try store.createRootIfNeeded()
            } catch {
                logger.error("Could not create the iCloud library folder: \(String(describing: error), privacy: .public)")
            }
            return
        }
        guard !FileManager.default.fileExists(atPath: location.path) else { return }
        do {
            try store.createRootIfNeeded()
            try StarterLibrary.write(to: store)
            logger.notice("Created the library with starter entries at \(self.location.path, privacy: .public)")
        } catch {
            logger.error("Could not create the library: \(String(describing: error), privacy: .public)")
        }
    }
}
