import ClickPasteCore
import Foundation

/// The recently pasted entries, saved in user defaults.
@MainActor
final class RecentsStore {
    /// User default holding the recent entry ids (relative paths), most recent first.
    static let defaultsKey = "RecentEntryIDs"

    private let defaults: UserDefaults
    private var recents: RecentEntries

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        recents = RecentEntries(ids: defaults.stringArray(forKey: Self.defaultsKey) ?? [])
    }

    /// Records `entry` as just pasted.
    func record(_ entry: Entry) {
        recents.record(entry.id)
        defaults.set(recents.ids, forKey: Self.defaultsKey)
    }

    /// The recent entries still in `library`, most recent first.
    func entries(in library: Folder) -> [Entry] {
        recents.entries(in: library)
    }
}
