import Foundation
import Testing
@testable import ClickPasteCore

/// A unique temporary library folder for editing tests, removed by `cleanUp()`.
private struct EditingLibrary {
    let root: URL
    var store: LibraryStore { LibraryStore(root: root) }

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClickPasteEditingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func write(_ path: String, _ text: String) throws {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(at: root.appending(path: path), withIntermediateDirectories: true)
    }

    /// The file's text, or `nil` if it cannot be read.
    func text(_ path: String) -> String? {
        try? String(contentsOf: root.appending(path: path), encoding: .utf8)
    }

    func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appending(path: path).path)
    }

    func remove(_ path: String) throws {
        try FileManager.default.removeItem(at: root.appending(path: path))
    }

    func cleanUp() { try? FileManager.default.removeItem(at: root) }
}

/// Removes an item the store moved to the Trash.
private func removeTrashed(_ url: URL?) {
    if let url { try? FileManager.default.removeItem(at: url) }
}

/// Runs `body` with a fresh library holding a small sample tree and an editor on it (autosave
/// effectively off unless asked for), and always removes the library afterwards.
@MainActor
private func withEditor(autosave: Duration = .seconds(3600),
                        _ body: (EditingLibrary, LibraryEditor) async throws -> Void) async throws {
    let lib = try EditingLibrary()
    defer { lib.cleanUp() }
    try lib.write("Hello.txt", "Hello {{name}}")
    try lib.write("Commands/ssh.txt", "ssh {{user}}@{{host:example.com}}")
    try lib.write("Commands/git status.txt", "git status --short")
    try lib.write("Commands/Docker/logs.txt", "docker logs -f {{container}}")
    try lib.write("Prompts/Résumé tips.txt", "Keep it short")
    try lib.makeFolder("Empty")
    let editor = LibraryEditor(store: lib.store, autosaveDelay: autosave)
    editor.reload()
    try await body(lib, editor)
}

/// Polls `condition` on the main actor until it holds or `seconds` pass.
@MainActor
private func eventually(timeout seconds: Double = 10, _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

@Suite("Library editing")
@MainActor
struct LibraryEditingTests {
    // MARK: Pure helpers

    @Test("Unique names count up past taken ones, ignoring case")
    func uniqueNames() {
        #expect(LibraryNaming.uniqueName("Untitled", avoiding: []) == "Untitled")
        #expect(LibraryNaming.uniqueName("Untitled", avoiding: ["Other"]) == "Untitled")
        #expect(LibraryNaming.uniqueName("Untitled", avoiding: ["untitled"]) == "Untitled 2")
        #expect(LibraryNaming.uniqueName("Untitled", avoiding: ["Untitled", "Untitled 2", "untitled 3"]) == "Untitled 4")
        #expect(LibraryNaming.uniqueName("New Folder", avoiding: ["New Folder", "New Folder 3"]) == "New Folder 2")
    }

    @Test("Search matches title or text, ignoring case and diacritics")
    func searchMatching() {
        let entry = Entry(relativePath: "Résumé.txt", title: "Résumé", body: "Café SSH notes")
        #expect(LibrarySearch.matches(entry, query: "resume"))
        #expect(LibrarySearch.matches(entry, query: "RÉSU"))
        #expect(LibrarySearch.matches(entry, query: "cafe"))
        #expect(LibrarySearch.matches(entry, query: "ssh"))
        #expect(LibrarySearch.matches(entry, query: "  notes  "))
        #expect(LibrarySearch.matches(entry, query: ""))
        #expect(!LibrarySearch.matches(entry, query: "docker"))
    }

    // MARK: Lists

    @Test("Each sidebar selection lists its entries")
    func entriesPerSidebarItem() async throws {
        try await withEditor { _, editor in
            #expect(editor.sidebarSelection == .allEntries)
            #expect(editor.entries.map(\.title) == ["git status", "Hello", "logs", "Résumé tips", "ssh"])

            editor.selectSidebar(.folder("Commands"))
            #expect(editor.entries.map(\.id) == ["Commands/git status.txt", "Commands/ssh.txt"])
            editor.selectSidebar(.folder("Commands/Docker"))
            #expect(editor.entries.map(\.id) == ["Commands/Docker/logs.txt"])
            editor.selectSidebar(.folder("Empty"))
            #expect(editor.entries.isEmpty)
            #expect(editor.selectedEntryID == nil)

            editor.recentIDs = ["Commands/ssh.txt", "Gone.txt", "Hello.txt"]
            editor.selectSidebar(.recentlyUsed)
            #expect(editor.entries.map(\.id) == ["Commands/ssh.txt", "Hello.txt"])
            #expect(editor.recentEntries.count == 2)
        }
    }

    @Test("A non-empty search lists matches from the whole library")
    func searchList() async throws {
        try await withEditor { _, editor in
            editor.selectSidebar(.folder("Empty"))
            editor.searchText = "RESUME"
            #expect(editor.isSearching)
            #expect(editor.entries.map(\.id) == ["Prompts/Résumé tips.txt"])
            editor.searchText = "{{"
            #expect(editor.entries.map(\.title) == ["Hello", "logs", "ssh"])
            editor.searchText = "nothing like this"
            #expect(editor.entries.isEmpty)
            editor.searchText = "   "
            #expect(editor.entries.isEmpty)  // whitespace only: back to the (empty) folder
            editor.selectSidebar(.allEntries)
            #expect(editor.searchText.isEmpty)
        }
    }

    @Test("Choosing a sidebar item selects its first entry unless the selection is listed")
    func sidebarSelectsFirst() async throws {
        try await withEditor { _, editor in
            editor.selectSidebar(.folder("Commands"))
            #expect(editor.selectedEntryID == "Commands/git status.txt")
            #expect(editor.draftText == "git status --short")
            editor.select("Commands/ssh.txt")
            editor.selectSidebar(.allEntries)
            #expect(editor.selectedEntryID == "Commands/ssh.txt")
        }
    }

    // MARK: Creating

    @Test("New entries land in the shown folder, are numbered, and get selected")
    func newEntryInFolder() async throws {
        try await withEditor { lib, editor in
            editor.selectSidebar(.folder("Commands"))
            #expect(editor.newEntry() == "Commands/Untitled.txt")
            #expect(editor.selectedEntryID == "Commands/Untitled.txt")
            #expect(editor.draftText.isEmpty)
            #expect(lib.text("Commands/Untitled.txt") == "")
            #expect(editor.newEntry() == "Commands/Untitled 2.txt")
            #expect(editor.entries.map(\.id).contains("Commands/Untitled 2.txt"))
            #expect(editor.sidebarSelection == .folder("Commands"))
        }
    }

    @Test("New entries go to the top level from All Entries, Recently Used and search")
    func newEntryAtTopLevel() async throws {
        try await withEditor { lib, editor in
            editor.selectSidebar(.recentlyUsed)
            #expect(editor.newEntry() == "Untitled.txt")
            #expect(editor.sidebarSelection == .allEntries)

            editor.selectSidebar(.folder("Commands"))
            editor.searchText = "ssh"
            #expect(editor.newEntry() == "Untitled 2.txt")
            #expect(editor.searchText.isEmpty)
            #expect(editor.sidebarSelection == .allEntries)
            #expect(editor.selectedEntryID == "Untitled 2.txt")
            #expect(lib.exists("Untitled 2.txt"))
            #expect(editor.entries.map(\.id).contains("Untitled 2.txt"))
        }
    }

    @Test("A new folder is made at the top level, shown, and put into renaming")
    func newFolder() async throws {
        try await withEditor { lib, editor in
            editor.selectSidebar(.folder("Commands"))
            #expect(editor.newFolder() == "New Folder")
            #expect(editor.sidebarSelection == .folder("New Folder"))
            #expect(editor.renamingFolderID == "New Folder")
            #expect(editor.entries.isEmpty)
            #expect(editor.root.folder(withID: "New Folder") != nil)

            #expect(editor.newFolder() == "New Folder 2")
            #expect(editor.renameFolder("New Folder 2", to: "Snippets"))
            #expect(editor.renamingFolderID == nil)
            #expect(editor.sidebarSelection == .folder("Snippets"))
            #expect(lib.exists("Snippets") && !lib.exists("New Folder 2"))
        }
    }

    // MARK: Renaming

    @Test("Renaming the selected entry moves the file and the selection follows")
    func renameEntry() async throws {
        try await withEditor { lib, editor in
            editor.select("Commands/ssh.txt")
            let revision = editor.draftRevision
            #expect(editor.renameEntry("Commands/ssh.txt", to: "  Remote shell "))
            #expect(editor.selectedEntryID == "Commands/Remote shell.txt")
            #expect(editor.selectedEntry?.title == "Remote shell")
            #expect(editor.titleError == nil)
            #expect(editor.draftRevision == revision)  // the text in the editor is left alone
            #expect(!lib.exists("Commands/ssh.txt"))
            #expect(lib.text("Commands/Remote shell.txt") == "ssh {{user}}@{{host:example.com}}")
        }
    }

    @Test("A taken or invalid title is refused with an inline error and nothing changes")
    func renameEntryFailures() async throws {
        try await withEditor { lib, editor in
            editor.select("Commands/ssh.txt")
            #expect(!editor.renameEntry("Commands/ssh.txt", to: "GIT STATUS"))
            #expect(editor.titleError == LibraryError.alreadyExists("GIT STATUS").message)
            #expect(editor.selectedEntryID == "Commands/ssh.txt")
            #expect(lib.text("Commands/git status.txt") == "git status --short")

            #expect(!editor.renameEntry("Commands/ssh.txt", to: "a/b"))
            #expect(editor.titleError == LibraryError.invalidName("a/b").message)
            #expect(!editor.renameEntry("Commands/ssh.txt", to: "   "))
            #expect(editor.titleError == LibraryError.invalidName("").message)
            #expect(editor.selectedEntryID == "Commands/ssh.txt")
            #expect(lib.exists("Commands/ssh.txt"))
            #expect(editor.lastError == nil)

            #expect(editor.renameEntry("Commands/ssh.txt", to: "ssh2"))
            #expect(editor.titleError == nil)
        }
    }

    @Test("Renaming a folder keeps the sidebar and the selected entry on it")
    func renameFolderFollows() async throws {
        try await withEditor { _, editor in
            editor.selectSidebar(.folder("Commands/Docker"))
            #expect(editor.selectedEntryID == "Commands/Docker/logs.txt")
            #expect(editor.renameFolder("Commands", to: "Shell"))
            #expect(editor.sidebarSelection == .folder("Shell/Docker"))
            #expect(editor.selectedEntryID == "Shell/Docker/logs.txt")
            #expect(editor.selectedEntry?.body == "docker logs -f {{container}}")

            #expect(!editor.renameFolder("Shell", to: "prompts"))
            #expect(editor.lastError == .alreadyExists("prompts"))
            #expect(editor.sidebarSelection == .folder("Shell/Docker"))
        }
    }

    // MARK: Moving

    @Test("Moving an entry follows it; a collision is an error")
    func moveEntry() async throws {
        try await withEditor { lib, editor in
            editor.select("Hello.txt")
            #expect(editor.moveEntry("Hello.txt", toFolder: "Prompts"))
            #expect(editor.selectedEntryID == "Prompts/Hello.txt")
            #expect(lib.exists("Prompts/Hello.txt") && !lib.exists("Hello.txt"))

            try lib.write("Commands/Hello.txt", "other")
            editor.reload()
            #expect(!editor.moveEntry("Prompts/Hello.txt", toFolder: "Commands"))
            #expect(editor.lastError == .alreadyExists("Hello"))
            #expect(editor.selectedEntryID == "Prompts/Hello.txt")
            #expect(lib.text("Commands/Hello.txt") == "other")

            #expect(editor.moveEntry("Prompts/Hello.txt", toFolder: ""))
            #expect(editor.selectedEntryID == "Hello.txt")
        }
    }

    // MARK: Deleting

    @Test("Deleting the selected entry trashes it and selects the next, else the previous")
    func deleteEntry() async throws {
        try await withEditor { lib, editor in
            editor.selectSidebar(.folder("Commands"))
            editor.newEntry()  // Commands: git status, ssh, Untitled
            editor.select("Commands/ssh.txt")
            editor.editText("ssh edited")
            let first = editor.deleteEntry("Commands/ssh.txt")
            defer { removeTrashed(first) }
            #expect(!lib.exists("Commands/ssh.txt"))
            if let first { #expect((try? String(contentsOf: first, encoding: .utf8)) == "ssh edited") }
            #expect(editor.selectedEntryID == "Commands/Untitled.txt")

            let second = editor.deleteEntry("Commands/Untitled.txt")
            defer { removeTrashed(second) }
            #expect(editor.selectedEntryID == "Commands/git status.txt")

            let third = editor.deleteEntry("Commands/git status.txt")
            defer { removeTrashed(third) }
            #expect(editor.selectedEntryID == nil)
            #expect(editor.draftText.isEmpty)
            #expect(editor.entries.isEmpty)
        }
    }

    @Test("Deleting an entry that is not selected keeps the selection")
    func deleteOtherEntry() async throws {
        try await withEditor { lib, editor in
            editor.select("Hello.txt")
            let trashed = editor.deleteEntry("Commands/ssh.txt")
            defer { removeTrashed(trashed) }
            #expect(editor.selectedEntryID == "Hello.txt")
            #expect(!lib.exists("Commands/ssh.txt"))
        }
    }

    @Test("Deleting the shown folder trashes it and shows a neighbouring folder")
    func deleteFolder() async throws {
        try await withEditor { lib, editor in
            editor.selectSidebar(.folder("Commands/Docker"))
            let first = editor.deleteFolder("Commands")
            defer { removeTrashed(first) }
            #expect(!lib.exists("Commands"))
            #expect(editor.sidebarSelection == .folder("Empty"))
            #expect(editor.selectedEntryID == nil)
            #expect(editor.root.folder(withID: "Commands") == nil)

            editor.selectSidebar(.folder("Prompts"))
            let second = editor.deleteFolder("Prompts")
            defer { removeTrashed(second) }
            #expect(editor.sidebarSelection == .folder("Empty"))  // nothing after it: the previous one

            let third = editor.deleteFolder("Empty")
            defer { removeTrashed(third) }
            #expect(editor.sidebarSelection == .allEntries)
            #expect(editor.selectedEntryID == "Hello.txt")
        }
    }

    // MARK: Text

    @Test("Pending text is written on flush and when the selection changes")
    func flushAndSelectionChange() async throws {
        try await withEditor { lib, editor in
            editor.select("Hello.txt")
            editor.editText("Hello {{name}}, again")
            #expect(editor.hasUnsavedChanges)
            #expect(lib.text("Hello.txt") == "Hello {{name}}")
            #expect(editor.flush())
            #expect(!editor.hasUnsavedChanges)
            #expect(lib.text("Hello.txt") == "Hello {{name}}, again")
            #expect(editor.root.entry(withID: "Hello.txt")?.body == "Hello {{name}}, again")

            editor.editText("changed before switching")
            editor.select("Commands/ssh.txt")
            #expect(lib.text("Hello.txt") == "changed before switching")
            #expect(editor.draftText == "ssh {{user}}@{{host:example.com}}")
            #expect(!editor.hasUnsavedChanges)
        }
    }

    @Test("Text is saved on its own shortly after typing stops, without replacing the draft")
    func autosave() async throws {
        try await withEditor(autosave: .milliseconds(50)) { lib, editor in
            editor.select("Hello.txt")
            let revision = editor.draftRevision
            editor.editText("typed")
            #expect(await eventually { !editor.hasUnsavedChanges })
            #expect(lib.text("Hello.txt") == "typed")
            #expect(editor.draftText == "typed")
            #expect(editor.draftRevision == revision)
        }
    }

    @Test("A change on disk replaces the draft only when there are no unsaved edits")
    func externalChanges() async throws {
        try await withEditor { lib, editor in
            editor.select("Hello.txt")
            let revision = editor.draftRevision
            try lib.write("Hello.txt", "changed elsewhere")
            editor.reload()
            #expect(editor.draftText == "changed elsewhere")
            #expect(editor.draftRevision == revision + 1)

            editor.editText("mine")
            try lib.write("Hello.txt", "theirs")
            editor.reload()
            #expect(editor.draftText == "mine")
            #expect(editor.hasUnsavedChanges)
            editor.flush()
            #expect(lib.text("Hello.txt") == "mine")
        }
    }

    @Test("A stale tree does not undo a save or drop the selection")
    func staleTree() async throws {
        try await withEditor { lib, editor in
            editor.select("Hello.txt")
            let stale = editor.root
            editor.editText("newer")
            editor.flush()
            editor.apply(stale)  // read before the save
            #expect(editor.draftText == "newer")
            #expect(editor.root.entry(withID: "Hello.txt")?.body == "newer")

            #expect(editor.renameEntry("Hello.txt", to: "Hi"))
            editor.apply(stale)  // read before the rename
            #expect(editor.selectedEntryID == "Hi.txt")
            #expect(lib.exists("Hi.txt"))
        }
    }

    @Test("Changes on disk arrive through the store's updates")
    func followsUpdates() async throws {
        try await withEditor { lib, editor in
            editor.select("Hello.txt")
            let follow = Task { [store = lib.store] in
                for await tree in store.updates() { editor.apply(tree) }
            }
            defer { follow.cancel() }
            try await Task.sleep(for: .milliseconds(300))  // let the watcher start
            try lib.write("Hello.txt", "from another app")
            #expect(await eventually { editor.draftText == "from another app" })
        }
    }

    @Test("A selected entry with no unsaved text that disappears clears the editor and is not recreated")
    func selectedEntryDisappears() async throws {
        try await withEditor { lib, editor in
            editor.select("Commands/ssh.txt")
            try lib.remove("Commands/ssh.txt")
            editor.reload()
            #expect(editor.selectedEntryID == nil)
            #expect(editor.selectedEntry == nil)
            #expect(editor.draftText.isEmpty)
            #expect(editor.notice == nil)
            #expect(editor.flush())
            #expect(!lib.exists("Commands/ssh.txt"))

            editor.select("Hello.txt")
            try FileManager.default.moveItem(at: lib.root.appending(path: "Hello.txt"),
                                             to: lib.root.appending(path: "Renamed.txt"))
            editor.reload()
            #expect(editor.selectedEntryID == nil)
            #expect(!lib.exists("Hello.txt"))
        }
    }

    @Test("Unsaved text is kept as a new entry when its file disappears")
    func unsavedTextSurvivesDisappearance() async throws {
        try await withEditor { lib, editor in
            // Seen through a tree update (the watcher's path).
            editor.select("Hello.txt")
            editor.editText("unsaved one")
            try FileManager.default.moveItem(at: lib.root.appending(path: "Hello.txt"),
                                             to: lib.root.appending(path: "Renamed.txt"))
            let renamedText = try String(contentsOf: lib.root.appending(path: "Renamed.txt"), encoding: .utf8)
            editor.reload()
            #expect(editor.selectedEntryID == "Hello.txt")
            #expect(editor.draftText == "unsaved one")
            #expect(!editor.hasUnsavedChanges)
            #expect(editor.notice != nil)
            #expect(try String(contentsOf: lib.root.appending(path: "Hello.txt"), encoding: .utf8) == "unsaved one")
            #expect(try String(contentsOf: lib.root.appending(path: "Renamed.txt"), encoding: .utf8) == renamedText)

            // Seen first by the save itself, with the entry's folder gone too.
            editor.notice = nil
            editor.select("Commands/ssh.txt")
            editor.editText("unsaved two")
            try FileManager.default.removeItem(at: lib.root.appending(path: "Commands"))
            #expect(editor.flush())
            #expect(editor.selectedEntryID == "ssh.txt")
            #expect(editor.notice != nil)
            #expect(editor.lastError == nil)
            #expect(try String(contentsOf: lib.root.appending(path: "ssh.txt"), encoding: .utf8) == "unsaved two")
            #expect(!lib.exists("Commands/ssh.txt"))
        }
    }
}
