import ClickPasteCore
import Foundation
import os

/// Looks after a library kept in iCloud: the first-time adoption on this Mac, asking for files
/// that are not on this Mac yet, and keeping both sides of a conflict as separate entries.
///
/// The library tree itself is still driven by the FSEvents watch in ``LibraryModel``; this class
/// only changes files on disk, and the watch picks the changes up.
///
/// Normally a live `NSMetadataQuery` over the container's Documents folder tells it what iCloud
/// holds. With the `ICloudFolderPath` test switch there is no query: adoption runs once at start,
/// judging the folder by what is on disk.
@MainActor
final class ICloudLibraryMonitor {
    /// User default set once this Mac has adopted the iCloud library.
    static let adoptedKey = "ICloudLibraryAdopted"
    /// How long the first gathering may take before adoption is left for the next launch.
    private static let gatheringTimeout: Duration = .seconds(15)

    private let store: LibraryStore
    private let localLibrary: URL
    private let usesQuery: Bool
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "com.clickpaste.app", category: "iCloud")

    private var started = false
    private var query: NSMetadataQuery?
    private var observers: [any NSObjectProtocol] = []
    private var timeoutTask: Task<Void, Never>?
    private var hasGathered = false
    /// Set when gathering took too long: no adoption this launch.
    private var adoptionPostponed = false

    /// - Parameters:
    ///   - store: the library in the iCloud folder.
    ///   - localLibrary: this Mac's standard local library folder; only ever read.
    ///   - usesQuery: `false` under the `ICloudFolderPath` test switch.
    init(store: LibraryStore, localLibrary: URL, usesQuery: Bool, defaults: UserDefaults = .standard) {
        self.store = store
        self.localLibrary = localLibrary
        self.usesQuery = usesQuery
        self.defaults = defaults
    }

    /// Starts the query (or, under the test switch, runs adoption from the folder on disk).
    func start() {
        guard !started else { return }
        started = true
        guard usesQuery else {
            adoptIfNeeded(iCloudHasItems: folderHasItems())
            return
        }

        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.gatheringFinished() }
            },
            center.addObserver(forName: .NSMetadataQueryDidUpdate, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.processResults() }
            },
        ]
        self.query = query
        guard query.start() else {
            logger.error("Could not start the iCloud query; adoption, downloads and conflicts are not handled this launch")
            return
        }
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.gatheringTimeout)
            guard !Task.isCancelled else { return }
            self?.gatheringTimedOut()
        }
    }

    func stop() {
        timeoutTask?.cancel()
        timeoutTask = nil
        query?.stop()
        query = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    // MARK: Query

    private func gatheringFinished() {
        guard let query, !hasGathered else { return }
        hasGathered = true
        timeoutTask?.cancel()
        timeoutTask = nil
        if !adoptionPostponed {
            adoptIfNeeded(iCloudHasItems: query.resultCount > 0)
        }
        processResults()
    }

    private func gatheringTimedOut() {
        guard !hasGathered else { return }
        adoptionPostponed = true
        logger.notice("iCloud did not finish listing the library within 15 seconds; first-time setup will be tried at the next launch")
    }

    /// Asks for every item not yet on this Mac, and resolves every entry with conflicts.
    private func processResults() {
        guard let query else { return }
        query.disableUpdates()
        defer { query.enableUpdates() }
        for index in 0..<query.resultCount {
            guard let item = query.result(at: index) as? NSMetadataItem,
                  let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
            let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
            let isDownloading = item.value(forAttribute: NSMetadataUbiquitousItemIsDownloadingKey) as? Bool ?? false
            if let status, status != NSMetadataUbiquitousItemDownloadingStatusCurrent, !isDownloading {
                do {
                    try FileManager.default.startDownloadingUbiquitousItem(at: url)
                } catch {
                    logger.error("Could not download \(url.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
                }
            }
            if item.value(forAttribute: NSMetadataUbiquitousItemHasUnresolvedConflictsKey) as? Bool == true {
                resolveConflicts(at: url)
            }
        }
    }

    // MARK: Adoption

    /// Applies ``LibraryAdoption`` once per Mac. Copying or seeding runs off the main thread;
    /// the default is recorded only after it succeeded.
    private func adoptIfNeeded(iCloudHasItems: Bool) {
        let alreadyAdopted = defaults.bool(forKey: Self.adoptedKey)
        let localHasContent = !alreadyAdopted && LibraryAdoption.hasContent(LibraryStore(root: localLibrary).load())
        let action = LibraryAdoption.decide(alreadyAdopted: alreadyAdopted, iCloudHasItems: iCloudHasItems,
                                            localLibraryHasContent: localHasContent)
        switch action {
        case .nothing:
            return
        case .useAsIs:
            markAdopted("the iCloud library already has items; using it as it is")
            return
        case .copyLocal, .seedStarter:
            break
        }
        let store = store
        let localLibrary = localLibrary
        Task { [weak self] in
            let result = await Task.detached { () -> Result<String, any Error> in
                do {
                    if action == .copyLocal {
                        let names = try LibraryCopy.copyItems(from: localLibrary, into: store.root)
                        return .success("copied \(names.count) items of the local library into iCloud")
                    }
                    try StarterLibrary.write(to: store)
                    return .success("wrote the starter entries into iCloud")
                } catch {
                    return .failure(error)
                }
            }.value
            switch result {
            case .success(let message):
                self?.markAdopted(message)
            case .failure(let error):
                self?.logger.error("First-time iCloud setup failed; it will be tried again at the next launch: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private func markAdopted(_ message: String) {
        defaults.set(true, forKey: Self.adoptedKey)
        logger.notice("Adopted the iCloud library: \(message, privacy: .public)")
    }

    /// Test switch only: whether the stand-in folder has any non-hidden item.
    private func folderHasItems() -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: store.root.path)) ?? []
        return names.contains { !$0.hasPrefix(".") }
    }

    // MARK: Conflicts

    /// Keeps the text of every conflicting version of the entry at `url` as a sibling entry
    /// (unless it matches the current text), then marks the conflicts resolved.
    ///
    /// Never loses text: if a sibling cannot be written, the conflict is left unresolved and
    /// logged, so it is tried again at the next update.
    private func resolveConflicts(at url: URL) {
        guard LibraryStore.entryExtensions.contains(url.pathExtension.lowercased()),
              let folder = folderPath(of: url),
              let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url), !versions.isEmpty else { return }
        let title = url.deletingPathExtension().lastPathComponent
        let current = Self.text(at: url)
        for version in versions {
            guard let text = Self.text(at: version.url) else {
                logger.error("Could not read a conflicting version of \(url.lastPathComponent, privacy: .public); left unresolved")
                return
            }
            if text != current {
                let copyTitle = ConflictCopy.title(for: title, computerName: version.localizedNameOfSavingComputer,
                                                   takenTitles: entryTitles(in: url.deletingLastPathComponent()))
                do {
                    try store.createEntry(inFolder: folder, title: copyTitle, body: text)
                    logger.notice("Kept a conflicting version of \(url.lastPathComponent, privacy: .public) as \(copyTitle, privacy: .public)")
                } catch {
                    logger.error("Could not keep a conflicting version of \(url.lastPathComponent, privacy: .public); left unresolved: \(String(describing: error), privacy: .public)")
                    return
                }
            }
            version.isResolved = true
        }
        do {
            try NSFileVersion.removeOtherVersionsOfItem(at: url)
        } catch {
            logger.error("Could not remove old versions of \(url.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    /// The folder holding `url`, relative to the library root, or `nil` if it is outside it.
    private func folderPath(of url: URL) -> String? {
        let root = store.root.standardizedFileURL.resolvingSymlinksInPath().path
        let dir = url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath().path
        if dir == root { return "" }
        guard dir.hasPrefix(root + "/") else { return nil }
        return String(dir.dropFirst(root.count + 1))
    }

    /// Titles of the entry files in `dir`.
    private func entryTitles(in dir: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names
            .filter { LibraryStore.entryExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
            .map { ($0 as NSString).deletingPathExtension }
    }

    private static func text(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(validating: data, as: UTF8.self)
    }
}
