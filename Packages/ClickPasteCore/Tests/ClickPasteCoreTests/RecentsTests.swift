import Testing
import ClickPasteCore

@Suite("Recents")
struct RecentsTests {
    @Test func startsEmpty() {
        #expect(RecentEntries().ids.isEmpty)
    }

    @Test func recordAddsToFront() {
        var recents = RecentEntries()
        recents.record("a.txt")
        recents.record("b.txt")
        #expect(recents.ids == ["b.txt", "a.txt"])
    }

    @Test func recordingAgainMovesToFrontWithoutDuplicating() {
        var recents = RecentEntries(ids: ["a.txt", "b.txt", "c.txt"])
        recents.record("c.txt")
        #expect(recents.ids == ["c.txt", "a.txt", "b.txt"])
        recents.record("c.txt")
        #expect(recents.ids == ["c.txt", "a.txt", "b.txt"])
    }

    @Test func capsAtFiveDroppingTheOldest() {
        var recents = RecentEntries()
        for name in ["1", "2", "3", "4", "5", "6"] { recents.record(name) }
        #expect(recents.ids == ["6", "5", "4", "3", "2"])
        #expect(RecentEntries.limit == 5)
    }

    @Test func savedIdsAreCleanedOnLoad() {
        let recents = RecentEntries(ids: ["a", "b", "a", "c", "d", "e", "f", "g"])
        #expect(recents.ids == ["a", "b", "c", "d", "e"])
    }

    @Test func entriesKeepOrderAndSkipMissingOnes() {
        let library = Folder(relativePath: "", name: "Library", entries: [
            Entry(relativePath: "Root.txt", title: "Root", body: "root"),
        ], subfolders: [
            Folder(relativePath: "Commands", name: "Commands", entries: [
                Entry(relativePath: "Commands/ssh.txt", title: "ssh", body: "ssh {{host}}"),
            ]),
        ])
        let recents = RecentEntries(ids: ["Commands/ssh.txt", "Gone.txt", "Root.txt"])
        #expect(recents.entries(in: library).map(\.id) == ["Commands/ssh.txt", "Root.txt"])
        // Filtering for display does not forget ids; an entry may come back (say, after a sync).
        #expect(recents.ids.count == 3)
    }

    @Test func entriesReflectCurrentContents() {
        let library = Folder(relativePath: "", name: "Library", entries: [
            Entry(relativePath: "a.txt", title: "a", body: "new body"),
        ])
        #expect(RecentEntries(ids: ["a.txt"]).entries(in: library).first?.body == "new body")
    }
}
