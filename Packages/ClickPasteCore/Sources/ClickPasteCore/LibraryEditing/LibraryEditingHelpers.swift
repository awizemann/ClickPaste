import Foundation

/// What the library window's sidebar can show: every entry, the recently used ones, or one folder.
public enum LibrarySidebarItem: Hashable, Sendable {
    /// Every entry in the library.
    case allEntries
    /// The recently pasted entries, most recent first.
    case recentlyUsed
    /// The entries directly inside the folder with this relative path.
    case folder(String)
}

/// Picking names that are not taken yet.
public enum LibraryNaming {
    /// `base` if no name in `taken` matches it (ignoring case), else the first of "`base` 2",
    /// "`base` 3", … that is free.
    public static func uniqueName(_ base: String, avoiding taken: some Sequence<String>) -> String {
        let used = Set(taken.map { $0.lowercased() })
        if !used.contains(base.lowercased()) { return base }
        var number = 2
        while used.contains("\(base) \(number)".lowercased()) { number += 1 }
        return "\(base) \(number)"
    }
}

/// Matching entries against the search text.
public enum LibrarySearch {
    /// Whether `entry`'s title or text contains `query`, ignoring case and diacritics.
    /// Surrounding whitespace in `query` is ignored; an empty query matches everything.
    public static func matches(_ entry: Entry, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if needle.isEmpty { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return entry.title.range(of: needle, options: options) != nil
            || entry.body.range(of: needle, options: options) != nil
    }
}

public extension Folder {
    /// The folder with the given relative path: this folder or one inside it, at any depth.
    func folder(withID id: Folder.ID) -> Folder? {
        if relativePath == id { return self }
        for subfolder in subfolders {
            if id == subfolder.relativePath || id.hasPrefix(subfolder.relativePath + "/"),
               let match = subfolder.folder(withID: id) {
                return match
            }
        }
        return nil
    }

    /// Every folder inside this one, at any depth, depth first (each folder before its children).
    var allSubfolders: [Folder] {
        subfolders.flatMap { [$0] + $0.allSubfolders }
    }
}

public extension LibraryError {
    /// A sentence describing the problem, for showing to the user.
    var message: String {
        switch self {
        case .invalidName(let name):
            name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "A name can’t be empty."
                : "“\(name)” can’t be used as a name. Names can’t contain “/” or “:” or start with a period."
        case .alreadyExists(let name):
            "There is already an item called “\(name)” in that folder."
        case .notFound(let path):
            "“\(path)” is no longer in the library."
        case .outsideRoot(let path):
            "“\(path)” is outside the library folder."
        case .ioFailure(let description):
            description
        }
    }
}
