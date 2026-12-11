/// The most recently pasted entries, most recent first, as entry identities (relative paths).
///
/// Holds at most ``limit`` distinct ids. Storage is the caller's business: ``ids`` is plain data
/// that can be saved and handed back to ``init(ids:)``.
public struct RecentEntries: Sendable, Equatable {
    /// The most ids kept.
    public static let limit = 5

    /// The ids, most recent first: distinct, at most ``limit``.
    public private(set) var ids: [Entry.ID]

    /// Creates the list from saved ids (most recent first), dropping repeats and anything past
    /// ``limit``.
    public init(ids: [Entry.ID] = []) {
        var seen = Set<Entry.ID>()
        self.ids = Array(ids.filter { seen.insert($0).inserted }.prefix(Self.limit))
    }

    /// Records `id` as the most recent: moves it to the front (or adds it there), then drops the
    /// oldest id if the list is over ``limit``.
    public mutating func record(_ id: Entry.ID) {
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
        if ids.count > Self.limit { ids.removeLast(ids.count - Self.limit) }
    }

    /// The recent entries that still exist in `library`, most recent first, as they are now
    /// (current title and body).
    public func entries(in library: Folder) -> [Entry] {
        ids.compactMap { library.entry(withID: $0) }
    }
}
