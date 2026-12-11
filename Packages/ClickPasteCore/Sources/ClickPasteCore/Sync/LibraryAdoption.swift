/// What a Mac does the first time it starts using the library in iCloud.
///
/// Runs once per Mac: after the action has been carried out the app records that this Mac has
/// adopted the iCloud library, and from then on the answer is ``nothing``.
public enum LibraryAdoption: Equatable, Sendable {
    /// This Mac has adopted the iCloud library before; do nothing.
    case nothing
    /// The iCloud folder already has content (another Mac put it there); use it as it is.
    case useAsIs
    /// The iCloud folder is empty and this Mac has a local library; copy it in (the local
    /// folder itself is left untouched).
    case copyLocal
    /// Both are empty; write the starter entries into the iCloud folder.
    case seedStarter

    /// Decides the first-time action.
    ///
    /// - Parameters:
    ///   - alreadyAdopted: whether this Mac has adopted the iCloud library before.
    ///   - iCloudHasItems: whether the iCloud folder holds any item at all.
    ///   - localLibraryHasContent: whether the local library has at least one entry or folder.
    public static func decide(alreadyAdopted: Bool, iCloudHasItems: Bool, localLibraryHasContent: Bool) -> LibraryAdoption {
        if alreadyAdopted { return .nothing }
        if iCloudHasItems { return .useAsIs }
        return localLibraryHasContent ? .copyLocal : .seedStarter
    }

    /// Whether `library` has at least one entry or folder at its top level.
    public static func hasContent(_ library: Folder) -> Bool {
        !library.entries.isEmpty || !library.subfolders.isEmpty
    }
}
