import Foundation

/// Where the library folder is.
enum LibraryLocation {
    /// User default holding a path that overrides the standard location, for example from the
    /// launch argument `-LibraryPath /some/folder`.
    static let overrideKey = "LibraryPath"

    /// The library folder: the `LibraryPath` user default if set, else
    /// `~/Library/Application Support/ClickPaste/Library`.
    static func resolve(defaults: UserDefaults = .standard) -> URL {
        if let path = defaults.string(forKey: overrideKey), !path.isEmpty {
            return URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory
            .appending(path: "ClickPaste", directoryHint: .isDirectory)
            .appending(path: "Library", directoryHint: .isDirectory)
    }
}
