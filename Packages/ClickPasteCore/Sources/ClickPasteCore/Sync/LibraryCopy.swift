import Foundation

/// Copies one library folder's contents into another, for a Mac that brings its local library
/// into iCloud.
public enum LibraryCopy {
    /// Copies every non-hidden top-level item (entry files and folders, with everything in them)
    /// of `source` into `destination`, creating `destination` if needed.
    ///
    /// An item whose name already exists in `destination` (compared case-insensitively) is
    /// skipped, never replaced. `source` is only read. Returns the names copied, sorted.
    @discardableResult
    public static func copyItems(from source: URL, into destination: URL) throws -> [String] {
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: destination, withIntermediateDirectories: true)
            let existing = Set(try manager.contentsOfDirectory(atPath: destination.path).map { $0.lowercased() })
            let names = try manager.contentsOfDirectory(atPath: source.path)
                .filter { !$0.hasPrefix(".") && !existing.contains($0.lowercased()) }
                .sorted()
            for name in names {
                try manager.copyItem(at: source.appending(path: name), to: destination.appending(path: name))
            }
            return names
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
    }
}
