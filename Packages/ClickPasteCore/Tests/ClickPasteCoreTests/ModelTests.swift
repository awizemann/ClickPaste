import Testing
import ClickPasteCore

@Suite("Model")
struct ModelTests {
    let library = Folder(
        relativePath: "",
        name: "Library",
        entries: [Entry(relativePath: "Hello.txt", title: "Hello", body: "Hello there")],
        subfolders: [
            Folder(
                relativePath: "Prompts",
                name: "Prompts",
                entries: [Entry(relativePath: "Prompts/Review.txt", title: "Review", body: "Review this")],
                subfolders: [
                    Folder(
                        relativePath: "Prompts/Work",
                        name: "Work",
                        entries: [Entry(relativePath: "Prompts/Work/Standup.txt", title: "Standup", body: "Yesterday:")]
                    ),
                ]
            ),
            Folder(relativePath: "Empty", name: "Empty", subfolders: [Folder(relativePath: "Empty/Inner", name: "Inner")]),
        ]
    )

    @Test("An entry's identity is its relative path, independent of its contents")
    func entryIdentityIsRelativePath() {
        let before = Entry(relativePath: "Prompts/Review.txt", title: "Review", body: "Old text")
        let after = Entry(relativePath: "Prompts/Review.txt", title: "Code review", body: "New text")

        #expect(before.id == "Prompts/Review.txt")
        #expect(before.id == after.id)
        #expect(before != after)
    }

    @Test("allEntries lists entries depth first, own entries before subfolders")
    func allEntriesIsDepthFirst() {
        #expect(library.allEntries.map(\.id) == [
            "Hello.txt",
            "Prompts/Review.txt",
            "Prompts/Work/Standup.txt",
        ])
    }

    @Test("entry(withID:) finds nested entries and returns nil for unknown paths")
    func lookupByID() {
        #expect(library.entry(withID: "Prompts/Work/Standup.txt")?.title == "Standup")
        #expect(library.entry(withID: "Prompts/Missing.txt") == nil)
    }

    @Test("A folder is empty only when no subfolder holds an entry")
    func emptiness() {
        #expect(library.isRoot)
        #expect(!library.isEmpty)
        #expect(library.subfolders[1].isEmpty)
        #expect(!library.subfolders[1].isRoot)
    }
}
