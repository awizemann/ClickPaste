import Foundation

/// Reads a library folder on disk into a `Folder` tree.
enum LibraryScanner {
    /// File extensions (lowercase) that count as entries.
    static let entryExtensions: Set<String> = ["txt", "md"]

    /// Reads the tree under `root`. A missing or unreadable root yields an empty root folder.
    static func scan(_ root: URL) -> Folder {
        scanFolder(at: root, relativePath: "", name: root.lastPathComponent)
    }

    private static func scanFolder(at url: URL, relativePath: String, name: String) -> Folder {
        var folder = Folder(relativePath: relativePath, name: name)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .ubiquitousItemDownloadingStatusKey]
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return folder }

        for child in children {
            let childName = child.lastPathComponent
            if childName.hasPrefix(".") { continue }
            let childPath = relativePath.isEmpty ? childName : relativePath + "/" + childName
            let values = try? child.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true {
                folder.subfolders.append(scanFolder(at: child, relativePath: childPath, name: childName))
            } else if values?.isRegularFile == true, values?.ubiquitousItemDownloadingStatus == .notDownloaded {
                // An iCloud file not yet on this Mac is left out, because reading it would wait
                // for the download. The download is asked for here, so this holds for any library
                // folder kept in iCloud Drive; the entry appears once it lands. Files outside
                // iCloud have no status.
                try? FileManager.default.startDownloadingUbiquitousItem(at: child)
            } else if values?.isRegularFile == true,
                      entryExtensions.contains(child.pathExtension.lowercased()),
                      let data = try? Data(contentsOf: child),
                      let body = String(validating: data, as: UTF8.self) {
                let title = child.deletingPathExtension().lastPathComponent
                folder.entries.append(Entry(relativePath: childPath, title: title, body: body))
            }
        }
        folder.subfolders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        folder.entries.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return folder
    }
}
