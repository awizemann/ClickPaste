import AppKit
import ClickPasteCore
import os

/// The app's view of the library: the current folder tree, kept up to date from disk for the
/// app's lifetime.
@MainActor
final class LibraryModel {
    /// The library folder.
    let location: URL
    /// The latest tree read from disk.
    private(set) var root: Folder

    private let store: LibraryStore
    private var watchTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "com.wizemann.ClickPaste", category: "Library")

    init(location: URL = LibraryLocation.resolve()) {
        self.location = location
        store = LibraryStore(root: location)
        root = Folder(relativePath: "", name: location.lastPathComponent)
    }

    /// Creates and seeds the library on first run, reads it, and starts following changes.
    func start() {
        guard watchTask == nil else { return }
        prepareFolder()
        root = store.load()
        watchTask = Task { [store, logger, weak self] in
            for await tree in store.updates() {
                self?.root = tree
            }
            logger.error("Stopped following library changes at \(store.root.path, privacy: .public)")
        }
    }

    func stop() {
        watchTask?.cancel()
        watchTask = nil
    }

    /// Opens the library folder in Finder.
    func showInFinder() {
        NSWorkspace.shared.open(location)
    }

    /// Seeds the starter entries only when the folder did not exist at all; an existing folder,
    /// empty or not, is left alone.
    private func prepareFolder() {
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
