import Foundation
import Testing
@testable import ClickPasteCore

/// A unique temporary library folder, removed when `cleanUp()` runs.
private struct TempLibrary {
    let root: URL
    var store: LibraryStore { LibraryStore(root: root) }

    init(create: Bool = true) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClickPasteLibraryTests-\(UUID().uuidString)", isDirectory: true)
        if create { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    }

    func write(_ path: String, _ text: String) throws {
        try writeData(path, Data(text.utf8))
    }

    func writeData(_ path: String, _ data: Data) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    func read(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
    }

    func cleanUp() { try? FileManager.default.removeItem(at: root) }
}

/// Runs `body` with a fresh temp library and always removes it afterwards.
private func withLibrary(create: Bool = true, _ body: (TempLibrary) async throws -> Void) async throws {
    let lib = try TempLibrary(create: create)
    do { try await body(lib) } catch { lib.cleanUp(); throw error }
    lib.cleanUp()
}

/// Collects published trees in the background so tests can await the next one with a timeout.
private actor Updates {
    private var trees: [Folder] = []
    private var consumed = 0
    private var finished = false
    private var task: Task<Void, Never>?

    static func watching(_ stream: AsyncStream<Folder>) async -> Updates {
        let updates = Updates()
        await updates.run(stream)
        return updates
    }

    private func run(_ stream: AsyncStream<Folder>) {
        task = Task { [self] in
            for await tree in stream { append(tree) }
            finish()
        }
    }

    private func append(_ tree: Folder) { trees.append(tree) }
    private func finish() { finished = true }

    /// The next unseen tree, or `nil` after `seconds` or when the stream has ended.
    func next(timeout seconds: Double = 10) async -> Folder? {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if consumed < trees.count {
                defer { consumed += 1 }
                return trees[consumed]
            }
            if finished { return nil }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return nil
    }

    /// Whether the stream has ended, waiting up to `seconds` for it to.
    func waitUntilFinished(timeout seconds: Double = 10) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while !finished && ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        return finished
    }

    func cancel() { task?.cancel() }
}

@Suite("Library store")
struct LibraryTests {
    // MARK: Read

    @Test("Reads a nested tree with identity, titles, bodies and Finder order")
    func readsNestedTree() async throws {
        try await withLibrary { lib in
            try lib.write("Item 10.txt", "ten")
            try lib.write("Item 2.txt", "two")
            try lib.write("Notes.MD", "# md\n")
            try lib.write("Prompts/Review.txt", "Review this\n")
            try lib.write("Prompts/Work/Standup.txt", "Yesterday:")
            try lib.write("Archive/Old.txt", "old")
            let tree = lib.store.load()
            #expect(tree.relativePath == "")
            #expect(tree.entries.map(\.title) == ["Item 2", "Item 10", "Notes"])
            #expect(tree.entries.map(\.relativePath) == ["Item 2.txt", "Item 10.txt", "Notes.MD"])
            #expect(tree.entries[2].body == "# md\n")
            #expect(tree.subfolders.map(\.name) == ["Archive", "Prompts"])
            let prompts = tree.subfolders[1]
            #expect(prompts.relativePath == "Prompts")
            #expect(prompts.entries == [Entry(relativePath: "Prompts/Review.txt", title: "Review", body: "Review this\n")])
            #expect(prompts.subfolders[0].relativePath == "Prompts/Work")
            #expect(tree.entry(withID: "Prompts/Work/Standup.txt")?.body == "Yesterday:")
        }
    }

    @Test("Skips hidden, non-text and non-UTF-8 files")
    func skipsUnwanted() async throws {
        try await withLibrary { lib in
            try lib.write("Keep.txt", "keep")
            try lib.write(".Hidden.txt", "no")
            try lib.write(".HiddenDir/Inside.txt", "no")
            try lib.write("Image.png", "no")
            try lib.write("NoExtension", "no")
            try lib.writeData("Bad.txt", Data([0xFF, 0xFE, 0xFD, 0x80]))
            let tree = lib.store.load()
            #expect(tree.entries.map(\.title) == ["Keep"])
            #expect(tree.subfolders.isEmpty)
        }
    }

    @Test("A missing root reads as empty and can be created")
    func missingRoot() async throws {
        try await withLibrary(create: false) { lib in
            #expect(lib.store.load().isEmpty)
            #expect(!lib.exists(""))
            try lib.store.createRootIfNeeded()
            #expect(lib.exists(""))
            try lib.store.createRootIfNeeded()
        }
    }

    @Test("Body bytes round-trip exactly")
    func bodyRoundTrip() async throws {
        try await withLibrary { lib in
            let body = "\u{FEFF}  leading\r\ntabs\t\n\n  trailing  \n\n é 日本 🎉"
            let path = try lib.store.createEntry(inFolder: "", title: "Odd", body: body)
            #expect(path == "Odd.txt")
            #expect(try Data(contentsOf: lib.root.appendingPathComponent(path)) == Data(body.utf8))
            #expect(lib.store.load().entries.first?.body == body)
            try lib.store.updateEntry(at: path, body: "")
            #expect(lib.store.load().entries.first?.body == "")
        }
    }

    // MARK: Edit

    @Test("Create entry and folder, including nested")
    func create() async throws {
        try await withLibrary { (lib) throws in
            #expect(try lib.store.createFolder(named: "Prompts", inFolder: "") == "Prompts")
            #expect(try lib.store.createFolder(named: "Work", inFolder: "Prompts") == "Prompts/Work")
            #expect(try lib.store.createEntry(inFolder: "Prompts/Work", title: "Hi", body: "x") == "Prompts/Work/Hi.txt")
            #expect(try lib.read("Prompts/Work/Hi.txt") == "x")
        }
    }

    @Test("Update, rename (keeping extension) and move entries")
    func updateRenameMove() async throws {
        try await withLibrary { lib in
            try lib.write("Note.md", "one")
            try lib.write("Dest/.keep", "")
            try lib.store.updateEntry(at: "Note.md", body: "two")
            #expect(try lib.read("Note.md") == "two")
            #expect(try lib.store.renameEntry(at: "Note.md", to: "Memo") == "Memo.md")
            #expect(lib.exists("Memo.md") && !lib.exists("Note.md"))
            #expect(try lib.store.moveEntry(at: "Memo.md", toFolder: "Dest") == "Dest/Memo.md")
            #expect(try lib.read("Dest/Memo.md") == "two")
            #expect(try lib.store.renameEntry(at: "Dest/Memo.md", to: "memo") == "Dest/memo.md")
        }
    }

    @Test("Rename and delete folders")
    func renameDeleteFolder() async throws {
        try await withLibrary { lib in
            try lib.write("A/One.txt", "1")
            #expect(try lib.store.renameFolder(at: "A", to: "B") == "B")
            #expect(lib.exists("B/One.txt") && !lib.exists("A"))
            let trashed = try lib.store.deleteFolder(at: "B")
            #expect(!lib.exists("B"))
            if let trashed { try? FileManager.default.removeItem(at: trashed) }
        }
    }

    @Test("Delete moves the entry to the Trash")
    func deleteToTrash() async throws {
        try await withLibrary { lib in
            try lib.write("Doomed.txt", "bye")
            let trashed = try lib.store.deleteEntry(at: "Doomed.txt")
            #expect(!lib.exists("Doomed.txt"))
            let url = try #require(trashed)
            defer { try? FileManager.default.removeItem(at: url) }
            #expect(FileManager.default.fileExists(atPath: url.path))
            #expect(try String(contentsOf: url, encoding: .utf8) == "bye")
        }
    }

    @Test("Name collisions are errors and nothing is overwritten")
    func collisions() async throws {
        try await withLibrary { lib in
            try lib.write("A.txt", "a")
            try lib.write("B.md", "b")
            try lib.write("Dir/A.txt", "other")
            try lib.write("Other/x.txt", "x")
            #expect(throws: LibraryError.alreadyExists("A")) { try lib.store.createEntry(inFolder: "", title: "A", body: "new") }
            #expect(throws: LibraryError.alreadyExists("a")) { try lib.store.createEntry(inFolder: "", title: "a", body: "new") }
            #expect(throws: LibraryError.alreadyExists("B")) { try lib.store.createEntry(inFolder: "", title: "B", body: "new") }
            #expect(throws: LibraryError.alreadyExists("B")) { try lib.store.renameEntry(at: "A.txt", to: "B") }
            #expect(throws: LibraryError.alreadyExists("A")) { try lib.store.moveEntry(at: "Dir/A.txt", toFolder: "") }
            #expect(throws: LibraryError.alreadyExists("Dir")) { try lib.store.createFolder(named: "Dir", inFolder: "") }
            #expect(throws: LibraryError.alreadyExists("Dir")) { try lib.store.renameFolder(at: "Other", to: "Dir") }
            #expect(try lib.read("A.txt") == "a")
            #expect(try lib.read("Dir/A.txt") == "other")
            #expect(lib.exists("Other/x.txt"))
        }
    }

    @Test("Invalid names are rejected", arguments: ["", "  ", "a/b", "a:b", ".hidden", "..", "."])
    func invalidNames(name: String) async throws {
        try await withLibrary { lib in
            try lib.write("Real.txt", "r")
            try lib.write("Folder/x.txt", "x")
            #expect(throws: LibraryError.invalidName(name)) { try lib.store.createEntry(inFolder: "", title: name, body: "") }
            #expect(throws: LibraryError.invalidName(name)) { try lib.store.renameEntry(at: "Real.txt", to: name) }
            #expect(throws: LibraryError.invalidName(name)) { try lib.store.createFolder(named: name, inFolder: "") }
            #expect(throws: LibraryError.invalidName(name)) { try lib.store.renameFolder(at: "Folder", to: name) }
        }
    }

    @Test("Paths that escape the root are rejected")
    func escapingRoot() async throws {
        try await withLibrary { lib in
            let outside = try TempLibrary()
            defer { outside.cleanUp() }
            try outside.write("Secret.txt", "secret")
            try lib.write("Real.txt", "r")

            #expect(throws: LibraryError.invalidName("..")) { try lib.store.updateEntry(at: "../Secret.txt", body: "x") }
            #expect(throws: LibraryError.invalidName("..")) { try lib.store.createEntry(inFolder: "../x", title: "T", body: "") }
            #expect(throws: LibraryError.invalidName("..")) { try lib.store.moveEntry(at: "Real.txt", toFolder: "a/../..") }
            #expect(throws: LibraryError.invalidName("")) { try lib.store.deleteEntry(at: "/etc/passwd") }
            #expect(throws: LibraryError.invalidName("")) { try lib.store.deleteFolder(at: "") }

            // A symlinked folder inside the root that points outside must not be writable through.
            try FileManager.default.createSymbolicLink(
                at: lib.root.appendingPathComponent("Link"), withDestinationURL: outside.root)
            #expect(throws: LibraryError.outsideRoot("Link")) { try lib.store.createEntry(inFolder: "Link", title: "T", body: "") }
            #expect(throws: LibraryError.outsideRoot("Link/Secret.txt")) { try lib.store.updateEntry(at: "Link/Secret.txt", body: "x") }
            #expect(try outside.read("Secret.txt") == "secret")
            #expect(!outside.exists("T.txt"))
        }
    }

    @Test("Missing items are reported as not found")
    func notFound() async throws {
        try await withLibrary { lib in
            #expect(throws: LibraryError.notFound("Nope.txt")) { try lib.store.updateEntry(at: "Nope.txt", body: "") }
            #expect(throws: LibraryError.notFound("Nope")) { try lib.store.createEntry(inFolder: "Nope", title: "T", body: "") }
            #expect(throws: LibraryError.notFound("Nope")) { try lib.store.deleteFolder(at: "Nope") }
        }
    }

    // MARK: Watch

    @Test("Publishes a fresh tree when files change, and not when nothing changed")
    func watchesChanges() async throws {
        try await withLibrary { lib in
            try lib.write("Sub/One.txt", "1")
            let updates = await Updates.watching(lib.store.updates())
            defer { Task { await updates.cancel() } }
            let initial = await updates.next()
            #expect(initial?.allEntries.map(\.title) == ["One"])

            try lib.write("Sub/Two.txt", "2")  // add, in a subfolder
            var tree = await updates.next()
            #expect(tree?.allEntries.map(\.title) == ["One", "Two"])

            try lib.write("Sub/One.txt", "edited")  // edit
            tree = await updates.next()
            #expect(tree?.entry(withID: "Sub/One.txt")?.body == "edited")

            try FileManager.default.moveItem(  // rename
                at: lib.root.appendingPathComponent("Sub/Two.txt"), to: lib.root.appendingPathComponent("Sub/Three.txt"))
            tree = await updates.next()
            #expect(tree?.allEntries.map(\.title) == ["One", "Three"])

            try FileManager.default.removeItem(at: lib.root.appendingPathComponent("Sub/Three.txt"))  // delete
            tree = await updates.next()
            #expect(tree?.allEntries.map(\.title) == ["One"])

            // Rewriting identical bytes changes nothing, so nothing is published.
            try lib.write("Sub/One.txt", "edited")
            let quiet = await updates.next(timeout: 1.5)
            #expect(quiet == nil)
        }
    }

    @Test("Stopping ends the stream")
    func stopEndsStream() async throws {
        try await withLibrary { lib in
            let stream = lib.store.updates()
            let consumer = Task { () -> Int in
                var count = 0
                for await _ in stream { count += 1 }
                return count
            }
            let updates = await Updates.watching(lib.store.updates())
            #expect(await updates.next() != nil)
            consumer.cancel()
            #expect(await consumer.value >= 0)  // returns only because cancellation ends the stream

            await updates.cancel()
            #expect(await updates.waitUntilFinished())

            // A later change must not crash or resurrect anything.
            try lib.write("After.txt", "x")
        }
    }
}
