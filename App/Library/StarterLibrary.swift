import ClickPasteCore

/// The entries written into a brand-new library so the menu has something to show.
enum StarterLibrary {
    struct Item {
        let folder: String
        let title: String
        let body: String
    }

    static let items: [Item] = [
        Item(folder: "Signatures", title: "Short signature", body: "Best regards,\n{{name}}\n"),
        Item(folder: "Signatures", title: "Thanks", body: "Thanks for the quick turnaround, much appreciated.\n"),
        Item(folder: "Prompts", title: "Code review", body: """
            Review this change as a senior engineer.
            - Look for real bugs first, style second.
            - Quote the line you are talking about.
            - Say plainly if it is fine to ship.

            """),
        Item(folder: "Prompts", title: "Summarise", body: "Summarise the following in {{count:5}} bullet points:\n"),
        Item(folder: "Commands", title: "ssh", body: "ssh {{user}}@{{host:example.com}}\n"),
        Item(folder: "Commands", title: "git status", body: "git status --short\n"),
        Item(folder: "Commands", title: "Find large files", body: "find {{folder:.}} -type f -size +{{size:100M}}\n"),
    ]

    /// Writes the starter folders and entries through `store`, whose root must exist.
    static func write(to store: LibraryStore) throws {
        var created = Set<String>()
        for item in items {
            if created.insert(item.folder).inserted {
                try store.createFolder(named: item.folder, inFolder: "")
            }
            try store.createEntry(inFolder: item.folder, title: item.title, body: item.body)
        }
    }
}
