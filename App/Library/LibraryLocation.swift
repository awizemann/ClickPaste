import ClickPasteCore
import Foundation

/// Where the library folder is.
enum LibraryLocation {
    /// User default holding a path that overrides the standard location, for example from the
    /// launch argument `-LibraryPath /some/folder`.
    static let overrideKey = "LibraryPath"

    /// The standard local library folder: `~/Library/Application Support/ClickPaste/Library`.
    static var localDefault: URL {
        URL.applicationSupportDirectory
            .appending(path: "ClickPaste", directoryHint: .isDirectory)
            .appending(path: "Library", directoryHint: .isDirectory)
    }

    /// Decides the library's place, once at launch: the `LibraryPath` user default if set, else
    /// the iCloud container's Documents folder when this build has iCloud and the Mac is signed in
    /// to it, else the standard local folder. The `ICloudFolderPath` test switch stands in for the
    /// container (and for a build with iCloud).
    static func resolve(defaults: UserDefaults = .standard) -> LibraryPlacement {
        let overridePath = defaults.string(forKey: overrideKey)
        var containerDocuments: URL?
        var buildHasICloud = false
        if let overridePath, !overridePath.isEmpty {
            // The given folder wins; no need to ask iCloud.
        } else if let testFolder = ICloudContainer.testFolder(defaults: defaults) {
            containerDocuments = testFolder
            buildHasICloud = true
        } else {
            buildHasICloud = ICloudContainer.isInThisBuild
            containerDocuments = buildHasICloud ? ICloudContainer.documentsFolder() : nil
        }
        return LibraryPlacement.choose(
            overridePath: overridePath,
            buildHasICloud: buildHasICloud,
            containerDocuments: containerDocuments,
            localDefault: localDefault
        )
    }
}
