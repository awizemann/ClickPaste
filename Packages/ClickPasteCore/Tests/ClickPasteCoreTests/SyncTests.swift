import Foundation
import Testing
@testable import ClickPasteCore

private let localDefault = URL(filePath: "/Users/someone/Library/Application Support/ClickPaste/Library", directoryHint: .isDirectory)
private let container = URL(filePath: "/Users/someone/Library/Mobile Documents/iCloud~com~clickpaste~app/Documents", directoryHint: .isDirectory)

@Suite("Library placement")
struct LibraryPlacementTests {
    @Test func overridePathWinsOverICloud() {
        let placement = LibraryPlacement.choose(
            overridePath: "/tmp/scratch", buildHasICloud: true, containerDocuments: container, localDefault: localDefault)
        #expect(placement == .custom(URL(filePath: "/tmp/scratch", directoryHint: .isDirectory)))
        #expect(placement.url.path == "/tmp/scratch")
    }

    @Test func overridePathExpandsTilde() {
        let placement = LibraryPlacement.choose(
            overridePath: "~/Snippets", buildHasICloud: false, containerDocuments: nil, localDefault: localDefault)
        guard case .custom(let url) = placement else {
            Issue.record("Expected a custom placement, got \(placement)")
            return
        }
        #expect(url.path == NSHomeDirectory() + "/Snippets")
    }

    @Test func emptyOverrideIsIgnored() {
        let placement = LibraryPlacement.choose(
            overridePath: "", buildHasICloud: true, containerDocuments: container, localDefault: localDefault)
        #expect(placement == .iCloud(container))
    }

    @Test func containerAndAccountGiveICloud() {
        let placement = LibraryPlacement.choose(
            overridePath: nil, buildHasICloud: true, containerDocuments: container, localDefault: localDefault)
        #expect(placement == .iCloud(container))
        #expect(placement.url == container)
    }

    @Test func buildWithICloudButNoContainerIsSignedOut() {
        let placement = LibraryPlacement.choose(
            overridePath: nil, buildHasICloud: true, containerDocuments: nil, localDefault: localDefault)
        #expect(placement == .local(localDefault, .signedOut))
        #expect(placement.url == localDefault)
    }

    @Test func buildWithoutICloudIsNotInThisBuild() {
        let placement = LibraryPlacement.choose(
            overridePath: nil, buildHasICloud: false, containerDocuments: nil, localDefault: localDefault)
        #expect(placement == .local(localDefault, .notInThisBuild))
    }

    @Test func buildWithoutICloudStaysLocalEvenWithAContainer() {
        let placement = LibraryPlacement.choose(
            overridePath: nil, buildHasICloud: false, containerDocuments: container, localDefault: localDefault)
        #expect(placement == .local(localDefault, .notInThisBuild))
    }
}

@Suite("Library adoption")
struct LibraryAdoptionTests {
    @Test(arguments: [(false, false), (false, true), (true, false), (true, true)])
    func alreadyAdoptedDoesNothing(iCloudHasItems: Bool, localHasContent: Bool) {
        #expect(LibraryAdoption.decide(alreadyAdopted: true, iCloudHasItems: iCloudHasItems,
                                       localLibraryHasContent: localHasContent) == .nothing)
    }

    @Test(arguments: [false, true])
    func iCloudWithItemsIsUsedAsIs(localHasContent: Bool) {
        #expect(LibraryAdoption.decide(alreadyAdopted: false, iCloudHasItems: true,
                                       localLibraryHasContent: localHasContent) == .useAsIs)
    }

    @Test func emptyICloudWithLocalLibraryCopiesLocal() {
        #expect(LibraryAdoption.decide(alreadyAdopted: false, iCloudHasItems: false, localLibraryHasContent: true) == .copyLocal)
    }

    @Test func emptyICloudWithoutLocalLibrarySeedsStarter() {
        #expect(LibraryAdoption.decide(alreadyAdopted: false, iCloudHasItems: false, localLibraryHasContent: false) == .seedStarter)
    }

    @Test func hasContentCountsTopLevelEntriesAndFolders() {
        let empty = Folder(relativePath: "", name: "Library")
        #expect(!LibraryAdoption.hasContent(empty))

        var withFolder = empty
        withFolder.subfolders = [Folder(relativePath: "Empty", name: "Empty")]
        #expect(LibraryAdoption.hasContent(withFolder))

        var withEntry = empty
        withEntry.entries = [Entry(relativePath: "Hi.txt", title: "Hi", body: "hello")]
        #expect(LibraryAdoption.hasContent(withEntry))
    }
}

@Suite("Conflict copy title")
struct ConflictCopyTests {
    @Test func namesTheComputer() {
        #expect(ConflictCopy.title(for: "Signature", computerName: "Anna's MacBook", takenTitles: ["Signature"])
            == "Signature (from Anna's MacBook)")
    }

    @Test(arguments: [nil, "", "   "] as [String?])
    func missingComputerNameFallsBack(name: String?) {
        #expect(ConflictCopy.title(for: "Signature", computerName: name, takenTitles: []) == "Signature (conflict)")
    }

    @Test func takenTitleGetsANumber() {
        let taken = ["Signature", "signature (from iMac)", "Signature (from iMac) 2"]
        #expect(ConflictCopy.title(for: "Signature", computerName: "iMac", takenTitles: taken) == "Signature (from iMac) 3")
    }

    @Test func takenFallbackGetsANumber() {
        #expect(ConflictCopy.title(for: "Note", computerName: nil, takenTitles: ["Note (Conflict)"]) == "Note (conflict) 2")
    }

    @Test func slashAndColonInComputerNameBecomeDashes() throws {
        let title = ConflictCopy.title(for: "Note", computerName: "Mac/Studio: Office", takenTitles: [])
        #expect(title == "Note (from Mac-Studio- Office)")

        // The result is accepted by the store as an entry name.
        let root = FileManager.default.temporaryDirectory
            .appending(path: "ClickPasteSyncTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LibraryStore(root: root)
        try store.createRootIfNeeded()
        let path = try store.createEntry(inFolder: "", title: title, body: "text")
        #expect(path == "Note (from Mac-Studio- Office).txt")
    }
}

@Suite("Library copy")
struct LibraryCopyTests {
    /// Two fresh temp folders, removed afterwards.
    private func withFolders(_ body: (URL, URL) throws -> Void) throws {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "ClickPasteSyncTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appending(path: "Local", directoryHint: .isDirectory)
        let destination = base.appending(path: "iCloud", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try body(source, destination)
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    @Test func copiesFoldersAndEntriesAndLeavesSourceAlone() throws {
        try withFolders { source, destination in
            try write("Best regards", to: source.appending(path: "Signatures/Short.txt"))
            try write("ssh {{host}}", to: source.appending(path: "Commands/Deep/ssh.md"))
            try write("Top", to: source.appending(path: "Top.txt"))
            try FileManager.default.createDirectory(at: source.appending(path: "Empty"), withIntermediateDirectories: true)
            try write("junk", to: source.appending(path: ".DS_Store"))

            let copied = try LibraryCopy.copyItems(from: source, into: destination)

            #expect(copied == ["Commands", "Empty", "Signatures", "Top.txt"])
            #expect(try read(destination.appending(path: "Signatures/Short.txt")) == "Best regards")
            #expect(try read(destination.appending(path: "Commands/Deep/ssh.md")) == "ssh {{host}}")
            #expect(try read(destination.appending(path: "Top.txt")) == "Top")
            #expect(FileManager.default.fileExists(atPath: destination.appending(path: "Empty").path))
            #expect(!FileManager.default.fileExists(atPath: destination.appending(path: ".DS_Store").path))

            // The copy reads as the same library.
            let original = LibraryStore(root: source).load()
            let copy = LibraryStore(root: destination).load()
            #expect(copy.entries == original.entries)
            #expect(copy.subfolders == original.subfolders)

            // The source is untouched.
            #expect(try read(source.appending(path: "Signatures/Short.txt")) == "Best regards")
            #expect(try FileManager.default.contentsOfDirectory(atPath: source.path).sorted()
                == [".DS_Store", "Commands", "Empty", "Signatures", "Top.txt"])
        }
    }

    @Test func skipsNamesAlreadyInTheDestination() throws {
        try withFolders { source, destination in
            try write("local", to: source.appending(path: "Signatures/Short.txt"))
            try write("local top", to: source.appending(path: "Top.txt"))
            try write("new", to: source.appending(path: "New.txt"))
            try write("cloud", to: destination.appending(path: "signatures/Other.txt"))
            try write("cloud top", to: destination.appending(path: "Top.txt"))

            let copied = try LibraryCopy.copyItems(from: source, into: destination)

            #expect(copied == ["New.txt"])
            #expect(try read(destination.appending(path: "Top.txt")) == "cloud top")
            #expect(!FileManager.default.fileExists(atPath: destination.appending(path: "signatures/Short.txt").path))
            #expect(try read(destination.appending(path: "New.txt")) == "new")
        }
    }

    @Test func missingSourceThrowsAndCopiesNothing() throws {
        try withFolders { source, destination in
            let missing = source.appending(path: "Nope", directoryHint: .isDirectory)
            #expect(throws: LibraryError.self) { try LibraryCopy.copyItems(from: missing, into: destination) }
            let names = try FileManager.default.contentsOfDirectory(atPath: destination.path)
            #expect(names.isEmpty)
        }
    }
}
