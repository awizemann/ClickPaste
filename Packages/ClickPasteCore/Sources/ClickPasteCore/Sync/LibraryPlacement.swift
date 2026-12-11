import Foundation

/// Where the library folder is, and why it is there.
///
/// Decided once at launch from three facts: whether a folder was given by hand (the `LibraryPath`
/// user default), whether this build was made with iCloud, and whether its iCloud container can
/// be reached (it cannot when the Mac is signed out of iCloud or iCloud Drive is off).
public enum LibraryPlacement: Equatable, Sendable {
    /// Why the library is a local folder rather than in iCloud.
    public enum LocalReason: Equatable, Sendable {
        /// This build has iCloud, but the Mac is not signed in to iCloud or iCloud Drive is off.
        case signedOut
        /// This build was made without iCloud, so it cannot sync whatever the Mac's state.
        case notInThisBuild
    }

    /// A folder given by hand (`LibraryPath`); it wins over everything else.
    case custom(URL)
    /// The Documents folder of the app's iCloud container.
    case iCloud(URL)
    /// The standard folder on this Mac only.
    case local(URL, LocalReason)

    /// The library folder.
    public var url: URL {
        switch self {
        case .custom(let url), .iCloud(let url), .local(let url, _): url
        }
    }

    /// Picks the library's place.
    ///
    /// - Parameters:
    ///   - overridePath: the `LibraryPath` user default; a non-empty value wins (`~` is expanded).
    ///   - buildHasICloud: whether this build was made with the iCloud capability.
    ///   - containerDocuments: the iCloud container's Documents folder, or `nil` when it cannot
    ///     be reached.
    ///   - localDefault: the standard local library folder.
    public static func choose(
        overridePath: String?,
        buildHasICloud: Bool,
        containerDocuments: URL?,
        localDefault: URL
    ) -> LibraryPlacement {
        if let overridePath, !overridePath.isEmpty {
            return .custom(URL(filePath: (overridePath as NSString).expandingTildeInPath, directoryHint: .isDirectory))
        }
        guard buildHasICloud else { return .local(localDefault, .notInThisBuild) }
        guard let containerDocuments else { return .local(localDefault, .signedOut) }
        return .iCloud(containerDocuments)
    }
}
