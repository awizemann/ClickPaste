import Foundation

/// The library on disk: a root folder of plain text files, read as a `Folder` tree, watched for
/// changes, and edited with safe file operations.
///
/// Paths taken and returned by the edit methods are relative to the root with `/` separators,
/// matching `Entry.relativePath` and `Folder.relativePath` (`""` is the root folder).
/// Watching uses FSEvents: it covers a whole tree with one stream, reports changes made by other
/// processes (editors, iCloud), and coalesces bursts natively.
public struct LibraryStore: Sendable {
    /// The library's root folder.
    public let root: URL

    /// Seconds of quiet FSEvents waits for before reporting a burst of changes.
    private static let debounce: TimeInterval = 0.25

    /// File extensions (lowercase) that count as entries.
    public static var entryExtensions: Set<String> { LibraryScanner.entryExtensions }

    /// Creates a store for the library at `root`. Nothing is read or created yet.
    public init(root: URL) {
        self.root = root
    }

    // MARK: Read

    /// Reads the current tree. A missing root yields an empty root folder.
    public func load() -> Folder {
        LibraryScanner.scan(root)
    }

    /// Creates the root folder (and any missing parents) if it does not exist.
    public func createRootIfNeeded() throws {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    // MARK: Watch

    /// Publishes the library tree: first the current tree, then a fresh tree after each burst of
    /// changes on disk, but only when it differs from the previous one published.
    ///
    /// Each call starts its own watch; ending iteration (or cancelling the consuming task) stops it
    /// and releases the FSEvents stream.
    public func updates() -> AsyncStream<Folder> {
        let root = root
        let latency = Self.debounce
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let (events, eventContinuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
            // Started before the first scan so no change can fall between the two.
            guard let watcher = FolderWatcher(path: root.path, latency: latency, onChange: eventContinuation) else {
                continuation.finish()
                return
            }
            let task = Task.detached {
                var last = LibraryScanner.scan(root)
                continuation.yield(last)
                for await _ in events {
                    let next = LibraryScanner.scan(root)
                    if next != last {
                        last = next
                        continuation.yield(next)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                watcher.stop()
                eventContinuation.finish()
                task.cancel()
            }
        }
    }

    // MARK: Edit entries

    /// Creates `title.txt` in `folder` with `body`. Returns the new entry's relative path.
    @discardableResult
    public func createEntry(inFolder folder: String, title: String, body: String) throws -> String {
        try validateName(title)
        let dir = try existingFolderURL(folder)
        if try entryNameTaken(title, in: dir, excluding: nil) { throw LibraryError.alreadyExists(title) }
        do {
            // Refuses to replace a file that appeared since the check above (another Mac, an editor).
            try Data(body.utf8).write(to: dir.appendingPathComponent(title + ".txt"), options: .withoutOverwriting)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            throw LibraryError.alreadyExists(title)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
        return join(folder, title + ".txt")
    }

    /// Replaces the body of the entry at `path`.
    public func updateEntry(at path: String, body: String) throws {
        let url = try existingEntryURL(path)
        try write(body, to: url)
    }

    /// Renames the entry at `path` to `title`, keeping its extension. Returns the new relative path.
    @discardableResult
    public func renameEntry(at path: String, to title: String) throws -> String {
        try validateName(title)
        let url = try existingEntryURL(path)
        let newName = title + "." + url.pathExtension
        let dir = url.deletingLastPathComponent()
        if newName == url.lastPathComponent { return path }
        if try entryNameTaken(title, in: dir, excluding: url.lastPathComponent) { throw LibraryError.alreadyExists(title) }
        try move(url, to: dir.appendingPathComponent(newName))
        return join(parent(of: path), newName)
    }

    /// Moves the entry at `path` into `folder`. Returns the new relative path.
    @discardableResult
    public func moveEntry(at path: String, toFolder folder: String) throws -> String {
        let url = try existingEntryURL(path)
        let dir = try existingFolderURL(folder)
        if parent(of: path) == folder { return path }
        let title = url.deletingPathExtension().lastPathComponent
        if try entryNameTaken(title, in: dir, excluding: nil) { throw LibraryError.alreadyExists(title) }
        try move(url, to: dir.appendingPathComponent(url.lastPathComponent))
        return join(folder, url.lastPathComponent)
    }

    /// Moves the entry at `path` to the Trash. Returns where it landed, if the system says.
    @discardableResult
    public func deleteEntry(at path: String) throws -> URL? {
        try trash(existingEntryURL(path))
    }

    // MARK: Edit folders

    /// Creates a folder called `name` inside `parent`. Returns the new folder's relative path.
    @discardableResult
    public func createFolder(named name: String, inFolder parent: String) throws -> String {
        try validateName(name)
        let dir = try existingFolderURL(parent)
        if try folderNameTaken(name, in: dir, excluding: nil) { throw LibraryError.alreadyExists(name) }
        do {
            try FileManager.default.createDirectory(at: dir.appendingPathComponent(name), withIntermediateDirectories: false)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
        return join(parent, name)
    }

    /// Renames the folder at `path` to `name`. Returns the new relative path.
    @discardableResult
    public func renameFolder(at path: String, to name: String) throws -> String {
        try validateName(name)
        let url = try existingFolderURL(path, allowRoot: false)
        if name == url.lastPathComponent { return path }
        let dir = url.deletingLastPathComponent()
        if try folderNameTaken(name, in: dir, excluding: url.lastPathComponent) { throw LibraryError.alreadyExists(name) }
        try move(url, to: dir.appendingPathComponent(name))
        return join(parent(of: path), name)
    }

    /// Moves the folder at `path`, with everything in it, to the Trash.
    @discardableResult
    public func deleteFolder(at path: String) throws -> URL? {
        try trash(existingFolderURL(path, allowRoot: false))
    }

    // MARK: Helpers

    /// Checks a single path component: non-empty, no `/` or `:`, not hidden (so not `.` or `..`).
    private func validateName(_ name: String) throws {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || name.contains("/") || name.contains(":") || name.hasPrefix(".") {
            throw LibraryError.invalidName(name)
        }
    }

    /// Resolves a relative path to a URL under the root, validating every component.
    private func url(for path: String) throws -> URL {
        var url = root
        if path.isEmpty { return url }
        for component in path.split(separator: "/", omittingEmptySubsequences: false) {
            try validateName(String(component))
            url.appendPathComponent(String(component))
        }
        return url
    }

    /// Throws `.outsideRoot` unless `url`'s real location (symlinks resolved) is the root or inside it.
    private func requireInsideRoot(_ url: URL, path: String) throws {
        let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
        let real = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard real == rootPath || real.hasPrefix(rootPath + "/") else { throw LibraryError.outsideRoot(path) }
    }

    private func existingFolderURL(_ path: String, allowRoot: Bool = true) throws -> URL {
        if path.isEmpty && !allowRoot { throw LibraryError.invalidName(path) }
        let url = try url(for: path)
        try requireInsideRoot(url, path: path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw LibraryError.notFound(path)
        }
        return url
    }

    private func existingEntryURL(_ path: String) throws -> URL {
        if path.isEmpty { throw LibraryError.invalidName(path) }
        let url = try url(for: path)
        try requireInsideRoot(url.deletingLastPathComponent(), path: path)
        var isDirectory: ObjCBool = false
        guard Self.isEntryFile(url), FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            throw LibraryError.notFound(path)
        }
        return url
    }

    private static func isEntryFile(_ url: URL) -> Bool {
        LibraryScanner.entryExtensions.contains(url.pathExtension.lowercased())
    }

    private func names(in dir: URL) throws -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: dir.path)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    /// Whether `title` is already used by a `.txt` or `.md` file (compared case-insensitively),
    /// ignoring the file named `excluding`.
    private func entryNameTaken(_ title: String, in dir: URL, excluding: String?) throws -> Bool {
        let wanted = Set(LibraryScanner.entryExtensions.map { (title + "." + $0).lowercased() })
        return try names(in: dir).contains { $0 != excluding && wanted.contains($0.lowercased()) }
    }

    private func folderNameTaken(_ name: String, in dir: URL, excluding: String?) throws -> Bool {
        try names(in: dir).contains { $0 != excluding && $0.lowercased() == name.lowercased() }
    }

    private func write(_ body: String, to url: URL) throws {
        do {
            try Data(body.utf8).write(to: url, options: .atomic)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    private func move(_ source: URL, to destination: URL) throws {
        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    private func trash(_ url: URL) throws -> URL? {
        do {
            var result: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &result)
            return result as URL?
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }

    private func join(_ folder: String, _ name: String) -> String {
        folder.isEmpty ? name : folder + "/" + name
    }

    private func parent(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }
}
