// TEMPORARY: sample data for the pointer menu until the real library is wired in.
// A later slice deletes this file and passes the loaded library to `PointerMenuPresenter`
// instead (see `AppDelegate`).

import ClickPasteCore

enum SampleLibrary {
    static let root = Folder(
        relativePath: "",
        name: "Library",
        subfolders: [
            Folder(relativePath: "Signatures", name: "Signatures", entries: [
                Entry(relativePath: "Signatures/Short.txt", title: "Short signature",
                      body: "Best regards,\nThe Team"),
                Entry(relativePath: "Signatures/Thanks.txt", title: "Thanks",
                      body: "Thanks for the quick turnaround, much appreciated."),
            ]),
            Folder(relativePath: "Prompts", name: "Prompts", entries: [
                Entry(relativePath: "Prompts/Code review.txt", title: "Code review", body: """
                    Review this change as a senior engineer.
                    - Look for real bugs first, style second.
                    - Quote the line you are talking about.
                    - Say plainly if it is fine to ship.
                    """),
                Entry(relativePath: "Prompts/Summarise.txt", title: "Summarise",
                      body: "Summarise the following in 5 bullet points:\n"),
            ]),
            Folder(relativePath: "Commands", name: "Commands", entries: [
                Entry(relativePath: "Commands/git status.txt", title: "git status", body: "git status --short\n"),
                Entry(relativePath: "Commands/Find large files.txt", title: "Find large files",
                      body: "find . -type f -size +100M\n"),
                Entry(relativePath: "Commands/ssh.txt", title: "ssh", body: "ssh {{user}}@{{host:example.com}}"),
            ]),
            Folder(relativePath: "Empty", name: "Empty"),
        ]
    )
}
