/// One saved snippet: a title shown in the menu and the text inserted when it is picked.
///
/// Entries are plain text files in the library, so an entry is identified by its file's path
/// relative to the library root (for example `"Prompts/Code review.txt"`). Two entries with the
/// same path are the same entry, even if their contents differ (say, before and after an edit);
/// use `==` to compare contents as well.
public struct Entry: Identifiable, Sendable, Hashable {
    /// The entry file's path relative to the library root, using `/` separators.
    public let relativePath: String

    /// The text shown for this entry in the menu.
    public var title: String

    /// The text inserted when the entry is picked.
    public var body: String

    /// The stable identity of the entry: its path relative to the library root.
    public var id: String { relativePath }

    /// Creates an entry.
    /// - Parameters:
    ///   - relativePath: The entry file's path relative to the library root, using `/` separators.
    ///   - title: The text shown for this entry in the menu.
    ///   - body: The text inserted when the entry is picked.
    public init(relativePath: String, title: String, body: String) {
        self.relativePath = relativePath
        self.title = title
        self.body = body
    }
}
