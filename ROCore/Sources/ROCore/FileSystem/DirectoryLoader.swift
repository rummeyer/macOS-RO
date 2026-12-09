import Foundation

/// Reads a directory into `Entry` values. Pure and synchronous; call it off the main actor.
public enum DirectoryLoader {
    static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isHiddenKey,
        .fileSizeKey, .contentModificationDateKey, .tagNamesKey,
    ]

    public static func load(_ directory: URL, showHidden: Bool) throws -> [Entry] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys,
            options: showHidden ? [] : [.skipsHiddenFiles])
        return urls.map(entry(for:))
    }

    public static func entry(for url: URL) -> Entry {
        let v = try? url.resourceValues(forKeys: Set(keys))
        let isLink = v?.isSymbolicLink ?? false
        var isDir = v?.isDirectory ?? false
        var isPackage = v?.isPackage ?? false
        if isLink {
            // Show links to directories as directories.
            let target = url.resolvingSymlinksInPath()
            let tv = try? target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            isDir = tv?.isDirectory ?? false
            isPackage = tv?.isPackage ?? false
        }
        return Entry(url: url, isDirectory: isDir, isPackage: isPackage, isSymlink: isLink,
                     isHidden: v?.isHidden ?? url.lastPathComponent.hasPrefix("."),
                     size: isDir && !isPackage ? nil : Int64(v?.fileSize ?? 0),
                     modified: v?.contentModificationDate, tags: v?.tagNames ?? [])
    }
}
