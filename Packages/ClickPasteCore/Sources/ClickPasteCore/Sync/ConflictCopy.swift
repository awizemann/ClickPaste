import Foundation

/// Names the entry made from a conflicting version of a file, so no one's text is lost when two
/// Macs changed the same entry at once.
public enum ConflictCopy {
    /// The title for the copy of `title` made from a version saved on `computerName`.
    ///
    /// Gives "Title (from Computer)", or "Title (conflict)" when the computer name is missing or
    /// blank. If that title is in `takenTitles` (compared case-insensitively), adds " 2", " 3", …
    /// until it is free. `/` and `:` in the computer name become `-`, so the result is a valid
    /// entry name whenever `title` is.
    public static func title(for title: String, computerName: String?, takenTitles: some Sequence<String>) -> String {
        let name = (computerName ?? "")
            .replacing("/", with: "-")
            .replacing(":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = name.isEmpty ? "\(title) (conflict)" : "\(title) (from \(name))"
        let taken = Set(takenTitles.map { $0.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var number = 2
        while taken.contains("\(base) \(number)".lowercased()) { number += 1 }
        return "\(base) \(number)"
    }
}
