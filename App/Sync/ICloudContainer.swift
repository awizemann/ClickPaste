import Foundation
import Security

/// The app's own iCloud container, and the test switch that stands in for it.
enum ICloudContainer {
    /// Test switch: a folder used in place of the container's Documents folder, for example from
    /// the launch argument `-ICloudFolderPath /some/folder`. With it set there is no metadata
    /// query; what iCloud holds is read from the folder on disk.
    static let testFolderKey = "ICloudFolderPath"

    /// The container identifier: "iCloud." followed by the bundle identifier.
    static var identifier: String {
        "iCloud." + (Bundle.main.bundleIdentifier ?? "com.clickpaste.app")
    }

    /// The test folder from the `ICloudFolderPath` user default, if set.
    static func testFolder(defaults: UserDefaults = .standard) -> URL? {
        guard let path = defaults.string(forKey: testFolderKey), !path.isEmpty else { return nil }
        return URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }

    /// Whether this build was made with the iCloud capability, read from the app's own code
    /// signature. Builds without a developer team have none.
    static var isInThisBuild: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let key = "com.apple.developer.icloud-container-identifiers" as CFString
        return SecTaskCopyValueForEntitlement(task, key, nil) != nil
    }

    /// The container's Documents folder, or `nil` when this build has no iCloud container or the
    /// Mac is not signed in to iCloud with iCloud Drive on.
    ///
    /// `url(forUbiquityContainerIdentifier:)` can take a moment and Apple advises calling it off
    /// the main thread. It is called here once, synchronously, at launch: ClickPaste is a menu bar
    /// app with no window open at that point, so nothing visible waits on it.
    static func documentsFolder() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: identifier)?
            .appending(path: "Documents", directoryHint: .isDirectory)
    }
}
