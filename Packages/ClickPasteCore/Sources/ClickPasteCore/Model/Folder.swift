/// A folder in the library: a named group of entries and subfolders, shown as a submenu.
///
/// A folder is identified by its path relative to the library root (for example `"Prompts"` or
/// `"Prompts/Work"`). The library root itself has the empty path `""`.
public struct Folder: Identifiable, Sendable, Hashable {
    /// The folder's path relative to the library root, using `/` separators; `""` for the root.
    public let relativePath: String

    /// The name shown for this folder in the menu.
    public var name: String

    /// The entries directly inside this folder, in display order.
    public var entries: [Entry]

    /// The folders directly inside this folder, in display order.
    public var subfolders: [Folder]

    /// The stable identity of the folder: its path relative to the library root.
    public var id: String { relativePath }

    /// Creates a folder.
    /// - Parameters:
    ///   - relativePath: The folder's path relative to the library root; `""` for the root.
    ///   - name: The name shown for this folder in the menu.
    ///   - entries: The entries directly inside this folder, in display order.
    ///   - subfolders: The folders directly inside this folder, in display order.
    public init(relativePath: String, name: String, entries: [Entry] = [], subfolders: [Folder] = []) {
        self.relativePath = relativePath
        self.name = name
        self.entries = entries
        self.subfolders = subfolders
    }

    /// Whether this folder is the library root.
    public var isRoot: Bool { relativePath.isEmpty }

    /// Whether this folder contains no entries, directly or in any subfolder.
    public var isEmpty: Bool {
        entries.isEmpty && subfolders.allSatisfy(\.isEmpty)
    }

    /// Every entry in this folder and its subfolders, depth first: this folder's own entries
    /// come first, then each subfolder's entries in order.
    public var allEntries: [Entry] {
        entries + subfolders.flatMap(\.allEntries)
    }

    /// Finds the entry with the given identity in this folder or any subfolder.
    /// - Parameter id: The entry's path relative to the library root.
    /// - Returns: The matching entry, or `nil` if there is none.
    public func entry(withID id: Entry.ID) -> Entry? {
        if let match = entries.first(where: { $0.id == id }) {
            return match
        }
        for subfolder in subfolders {
            if let match = subfolder.entry(withID: id) {
                return match
            }
        }
        return nil
    }
}
