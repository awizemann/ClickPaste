import Foundation
import Observation

/// The state and operations behind the library window: the current tree, what is selected, the
/// search, the text being edited, and every edit, all done through a `LibraryStore`.
///
/// This is the app's single copy of the library tree: the pointer menu reads ``root`` too. Feed it
/// trees from `LibraryStore.updates()` with ``apply(_:)``; after each of its own edits it re-reads
/// the folder at once with ``reload()``, so changes show up without waiting for the watcher.
///
/// Text edits are kept in ``draftText`` and written ``autosaveDelay`` after the last change, or at
/// once by ``flush()`` (which selection changes and every other edit call first). While there are
/// unsaved changes the draft wins over the file on disk; with none, a change on disk replaces the
/// draft (and bumps ``draftRevision`` so a text view knows to reload).
///
/// Store errors are kept in ``lastError`` (or ``titleError`` for a rename of the selected entry)
/// for the window to show.
@MainActor
@Observable
public final class LibraryEditor {
    /// The library on disk.
    public let store: LibraryStore
    /// How long after the last text change the draft is written.
    public let autosaveDelay: Duration

    /// The current library tree.
    public private(set) var root: Folder
    /// Recently used entry ids, most recent first, kept up to date by the app.
    public var recentIDs: [Entry.ID] = []
    /// What the sidebar shows.
    public private(set) var sidebarSelection: LibrarySidebarItem = .allEntries
    /// The entry in the editor, by relative path.
    public private(set) var selectedEntryID: Entry.ID?
    /// The search text; when not empty, ``entries`` shows matches from the whole library.
    public var searchText = ""
    /// The selected entry's text as being edited.
    public private(set) var draftText = ""
    /// Goes up whenever ``draftText`` is replaced from outside the editor (another entry was
    /// selected, or the file changed on disk), never for the user's own typing.
    public private(set) var draftRevision = 0
    /// Whether ``draftText`` has changes not yet written to disk.
    public private(set) var hasUnsavedChanges = false
    /// The folder whose name is being edited in place, if any.
    public var renamingFolderID: Folder.ID?
    /// Why the last rename of the selected entry failed; cleared on success or a new selection.
    public var titleError: String?
    /// The last store error not shown inline; the window clears it once shown.
    public var lastError: LibraryError?

    /// Something the user should be told that is not a failure (for example that unsaved text
    /// was kept under a new name). The window shows it and sets it back to `nil`.
    public var notice: String?

    @ObservationIgnored private var autosaveTask: Task<Void, Never>?

    /// - Parameters:
    ///   - store: The library to edit.
    ///   - autosaveDelay: How long after the last text change the draft is written.
    public init(store: LibraryStore, autosaveDelay: Duration = .milliseconds(500)) {
        self.store = store
        self.autosaveDelay = autosaveDelay
        root = Folder(relativePath: "", name: store.root.lastPathComponent)
    }

    // MARK: Derived state

    /// The entry in the editor, as it is on disk.
    public var selectedEntry: Entry? {
        selectedEntryID.flatMap { root.entry(withID: $0) }
    }

    /// The recently used entries still in the library, most recent first.
    public var recentEntries: [Entry] {
        RecentEntries(ids: recentIDs).entries(in: root)
    }

    /// The entries to list: search matches from the whole library when searching, else the
    /// entries of the sidebar selection.
    public var entries: [Entry] {
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return Self.sortedByTitle(root.allEntries.filter { LibrarySearch.matches($0, query: searchText) })
        }
        switch sidebarSelection {
        case .allEntries: return Self.sortedByTitle(root.allEntries)
        case .recentlyUsed: return recentEntries
        case .folder(let path): return root.folder(withID: path)?.entries ?? []
        }
    }

    /// Whether the list is showing search results.
    public var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: Following the disk

    /// Reads the library again and applies it.
    public func reload() {
        apply(store.load())
    }

    /// Takes a newer tree (for example from `LibraryStore.updates()`).
    ///
    /// If the tree disagrees with the disk about the selected entry (it was read before a later
    /// write), the folder is read again rather than trusting it. A selected entry that is gone
    /// clears the editor; a changed one replaces the draft unless the draft has unsaved changes.
    public func apply(_ tree: Folder) {
        var tree = tree
        if let id = selectedEntryID, tree.entry(withID: id)?.body != diskBody(of: id) {
            tree = store.load()
        } else if case .folder(let path) = sidebarSelection, tree.folder(withID: path) == nil {
            // Possibly read before that folder was created here; ask the disk before giving it up.
            tree = store.load()
        }
        root = tree
        if case .folder(let path) = sidebarSelection, tree.folder(withID: path) == nil {
            sidebarSelection = .allEntries
        }
        if let renaming = renamingFolderID, tree.folder(withID: renaming) == nil {
            renamingFolderID = nil
        }
        guard let id = selectedEntryID else { return }
        if let entry = tree.entry(withID: id) {
            if !hasUnsavedChanges && entry.body != draftText {
                replaceDraft(with: entry.body)
            }
        } else if hasUnsavedChanges {
            keepDraftAsNewEntry(replacing: id)
        } else {
            setSelection(nil)
        }
    }

    /// The entry at `id` is gone from the disk while its text had unsaved changes. The old file
    /// is not brought back; the unsaved text is written as a new entry beside where it was (at
    /// the top level if its folder is gone too), selected, and the user is told. If even that
    /// fails, the text stays in the editor, unsaved, and the error is reported.
    private func keepDraftAsNewEntry(replacing id: Entry.ID) {
        autosaveTask?.cancel()
        autosaveTask = nil
        let name = ((id as NSString).lastPathComponent as NSString).deletingPathExtension
        var tree = store.load()
        var folder = (id as NSString).deletingLastPathComponent
        if tree.folder(withID: folder) == nil { folder = "" }
        var taken = Set((tree.folder(withID: folder)?.entries ?? []).map(\.title))
        for _ in 0..<100 {
            let title = LibraryNaming.uniqueName(name, avoiding: taken)
            do {
                let path = try store.createEntry(inFolder: folder, title: title, body: draftText)
                tree = store.load()
                root = tree
                hasUnsavedChanges = false
                selectedEntryID = path
                titleError = nil
                notice = "“\(name)” was removed from the library while you were editing it. "
                    + "Your unsaved text was kept as “\(title)”."
                return
            } catch LibraryError.alreadyExists {
                taken.insert(title)
            } catch {
                report(error)
                return
            }
        }
    }

    // MARK: Selection

    /// Shows `item` in the list and clears the search. If the selected entry is not in the new
    /// list, the list's first entry is selected instead.
    public func selectSidebar(_ item: LibrarySidebarItem) {
        searchText = ""
        sidebarSelection = item
        if let id = selectedEntryID, entries.contains(where: { $0.id == id }) { return }
        select(entries.first?.id)
    }

    /// Selects an entry (or nothing), writing any unsaved text of the previous one first. If that
    /// write fails, the selection stays so the text is not lost.
    public func select(_ id: Entry.ID?) {
        guard id != selectedEntryID else { return }
        guard flush() else { return }
        setSelection(id.flatMap { root.entry(withID: $0) == nil ? nil : $0 })
    }

    /// Selects the first listed entry when nothing is selected.
    public func selectFirstEntryIfNeeded() {
        if selectedEntry == nil { select(entries.first?.id) }
    }

    // MARK: Text

    /// The user changed the selected entry's text. It is written after ``autosaveDelay``.
    public func editText(_ text: String) {
        guard selectedEntryID != nil, text != draftText else { return }
        draftText = text
        hasUnsavedChanges = true
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self, autosaveDelay] in
            try? await Task.sleep(for: autosaveDelay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes unsaved text now. Returns `false` if it could not be written and the text is
    /// still unsaved (the error is in ``lastError``); `true` otherwise.
    @discardableResult
    public func flush() -> Bool {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard hasUnsavedChanges, let id = selectedEntryID else { return true }
        do {
            try store.updateEntry(at: id, body: draftText)
            hasUnsavedChanges = false
            reload()
            return true
        } catch let error as LibraryError {
            if case .notFound = error {
                // The file went away. It is not brought back; the text is kept as a new entry.
                keepDraftAsNewEntry(replacing: id)
                return !hasUnsavedChanges
            }
            lastError = error
            return false
        } catch {
            lastError = .ioFailure(error.localizedDescription)
            return false
        }
    }

    // MARK: Entries

    /// Creates "Untitled" (or "Untitled 2", …) in the folder shown in the sidebar, or at the top
    /// level when All Entries, Recently Used or a search is showing (the list then switches to
    /// All Entries so the new entry is visible), and selects it. Returns its id.
    @discardableResult
    public func newEntry() -> Entry.ID? {
        guard flush() else { return nil }
        var folder = ""
        if !isSearching, case .folder(let path) = sidebarSelection { folder = path }
        searchText = ""
        if folder.isEmpty { sidebarSelection = .allEntries }
        var taken = Set((root.folder(withID: folder)?.entries ?? []).map(\.title))
        for _ in 0..<100 {
            let title = LibraryNaming.uniqueName("Untitled", avoiding: taken)
            do {
                let path = try store.createEntry(inFolder: folder, title: title, body: "")
                reload()
                setSelection(path)
                return path
            } catch LibraryError.alreadyExists {
                taken.insert(title)  // a file the tree does not show (another extension, unreadable)
            } catch {
                report(error)
                return nil
            }
        }
        return nil
    }

    /// Renames an entry; the selection follows it. Trims surrounding whitespace. On failure the
    /// error goes to ``titleError`` when the entry is selected, else to ``lastError``.
    @discardableResult
    public func renameEntry(_ id: Entry.ID, to title: String) -> Bool {
        let isSelected = id == selectedEntryID
        if isSelected { guard flush() else { return false } }
        do {
            let newPath = try store.renameEntry(at: id, to: title.trimmingCharacters(in: .whitespacesAndNewlines))
            if isSelected {
                selectedEntryID = newPath
                titleError = nil
            }
            reload()
            return true
        } catch {
            if isSelected, let error = error as? LibraryError {
                titleError = error.message
            } else {
                report(error)
            }
            return false
        }
    }

    /// Moves an entry into `folder` (`""` for the top level); the selection follows it.
    @discardableResult
    public func moveEntry(_ id: Entry.ID, toFolder folder: Folder.ID) -> Bool {
        let isSelected = id == selectedEntryID
        if isSelected { guard flush() else { return false } }
        do {
            let newPath = try store.moveEntry(at: id, toFolder: folder)
            if isSelected { selectedEntryID = newPath }
            reload()
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Moves an entry to the Trash (with its latest text). If it was selected, the next entry in
    /// the list is selected, else the previous one. Returns where it landed, if known.
    @discardableResult
    public func deleteEntry(_ id: Entry.ID) -> URL? {
        let isSelected = id == selectedEntryID
        if isSelected { guard flush() else { return nil } }
        let listed = entries.map(\.id)
        var neighbour: Entry.ID?
        if let index = listed.firstIndex(of: id) {
            neighbour = index + 1 < listed.count ? listed[index + 1] : (index > 0 ? listed[index - 1] : nil)
        }
        do {
            let trashed = try store.deleteEntry(at: id)
            if isSelected { setSelection(nil) }
            reload()
            if isSelected, let neighbour, root.entry(withID: neighbour) != nil { setSelection(neighbour) }
            return trashed
        } catch {
            report(error)
            return nil
        }
    }

    // MARK: Folders

    /// Creates "New Folder" (or "New Folder 2", …) at the top level, shows it in the sidebar and
    /// starts renaming it. Returns its id.
    @discardableResult
    public func newFolder() -> Folder.ID? {
        guard flush() else { return nil }
        var taken = Set(root.subfolders.map(\.name))
        for _ in 0..<100 {
            let name = LibraryNaming.uniqueName("New Folder", avoiding: taken)
            do {
                let path = try store.createFolder(named: name, inFolder: "")
                reload()
                selectSidebar(.folder(path))
                renamingFolderID = path
                return path
            } catch LibraryError.alreadyExists {
                taken.insert(name)
            } catch {
                report(error)
                return nil
            }
        }
        return nil
    }

    /// Renames a folder and ends in-place renaming; the sidebar and entry selections follow it.
    @discardableResult
    public func renameFolder(_ id: Folder.ID, to name: String) -> Bool {
        renamingFolderID = nil
        guard flush() else { return false }
        do {
            let newPath = try store.renameFolder(at: id, to: name.trimmingCharacters(in: .whitespacesAndNewlines))
            if case .folder(let path) = sidebarSelection, let moved = Self.rebase(path, from: id, to: newPath) {
                sidebarSelection = .folder(moved)
            }
            if let entryID = selectedEntryID, let moved = Self.rebase(entryID, from: id, to: newPath) {
                selectedEntryID = moved
            }
            reload()
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Moves a folder and everything in it to the Trash. If the sidebar showed it (or a folder
    /// inside it), the next folder is shown, else the previous one, else All Entries. Returns
    /// where it landed, if known.
    @discardableResult
    public func deleteFolder(_ id: Folder.ID) -> URL? {
        guard flush() else { return nil }
        let folders = root.allSubfolders.map(\.relativePath)
        let outside = folders.filter { Self.rebase($0, from: id, to: id) == nil }
        var neighbour = LibrarySidebarItem.allEntries
        if let index = folders.firstIndex(of: id) {
            if let next = folders[(index + 1)...].first(where: outside.contains) {
                neighbour = .folder(next)
            } else if let previous = folders[..<index].last(where: outside.contains) {
                neighbour = .folder(previous)
            }
        }
        var wasShown = false
        if case .folder(let path) = sidebarSelection { wasShown = Self.rebase(path, from: id, to: id) != nil }
        do {
            let trashed = try store.deleteFolder(at: id)
            if let entryID = selectedEntryID, Self.rebase(entryID, from: id, to: id) != nil {
                setSelection(nil)
            }
            if renamingFolderID.map({ Self.rebase($0, from: id, to: id) != nil }) == true {
                renamingFolderID = nil
            }
            reload()
            if wasShown {
                selectSidebar(neighbour)
            } else if selectedEntryID == nil {
                selectFirstEntryIfNeeded()
            }
            return trashed
        } catch {
            report(error)
            return nil
        }
    }

    // MARK: Helpers

    private func setSelection(_ id: Entry.ID?) {
        autosaveTask?.cancel()
        autosaveTask = nil
        selectedEntryID = id
        titleError = nil
        hasUnsavedChanges = false
        replaceDraft(with: id.flatMap { root.entry(withID: $0)?.body } ?? "")
    }

    private func replaceDraft(with text: String) {
        draftText = text
        draftRevision += 1
    }

    private func report(_ error: any Error) {
        lastError = (error as? LibraryError) ?? .ioFailure(error.localizedDescription)
    }

    /// The text of the entry file at `id` as it is on disk now, or `nil` if it is missing or not
    /// UTF-8 (so it would not be in a scanned tree either).
    private func diskBody(of id: Entry.ID) -> String? {
        guard let data = try? Data(contentsOf: store.root.appending(path: id)) else { return nil }
        return String(validating: data, as: UTF8.self)
    }

    /// `path` with its leading `old` folder path replaced by `new`, or `nil` if `path` is not
    /// `old` itself or inside it.
    private static func rebase(_ path: String, from old: String, to new: String) -> String? {
        if path == old { return new }
        guard path.hasPrefix(old + "/") else { return nil }
        return new + path.dropFirst(old.count)
    }

    private static func sortedByTitle(_ entries: [Entry]) -> [Entry] {
        entries.sorted {
            switch $0.title.localizedStandardCompare($1.title) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: $0.relativePath < $1.relativePath
            }
        }
    }
}
