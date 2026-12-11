/// Why a library edit was refused or failed.
public enum LibraryError: Error, Sendable, Equatable {
    /// The name or path is not usable: empty, contains `/` or `:`, starts with `.`, or is `..`.
    case invalidName(String)

    /// An item with that name already exists in the destination folder.
    case alreadyExists(String)

    /// The entry or folder (given by relative path) does not exist.
    case notFound(String)

    /// The resolved location is not inside the library root.
    case outsideRoot(String)

    /// The file system reported an error; the associated text is its description.
    case ioFailure(String)
}
