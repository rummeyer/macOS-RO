import Foundation

/// Turns what the user typed into the path field into a directory URL.
///
/// Like RO's path gadget: `~` is expanded, relative paths are taken from the
/// current directory, `..` is resolved, and the last component is completed
/// (`~/Doc` → `~/Documents`).
public enum PathResolver {
    public static func expand(_ input: String, relativeTo base: URL?,
                              home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return base ?? home }
        if text == "~" { return home.standardizedFileURL }
        if text.hasPrefix("~/") { text = home.path + text.dropFirst(1) }
        if text.hasPrefix("/") { return URL(fileURLWithPath: text).standardizedFileURL }
        let root = base ?? home
        return root.appendingPathComponent(text).standardizedFileURL
    }

    /// Completes the last path component if the path does not exist.
    /// Exact (case-insensitive) matches win over prefix matches; among prefix
    /// matches directories win, then the alphabetically first one.
    public static func complete(_ url: URL, fileManager: FileManager = .default) -> URL {
        if fileManager.fileExists(atPath: url.path) { return url }
        let parent = url.deletingLastPathComponent()
        let prefix = url.lastPathComponent.lowercased()
        guard !prefix.isEmpty,
              let names = try? fileManager.contentsOfDirectory(atPath: parent.path) else { return url }
        if let exact = names.first(where: { $0.lowercased() == prefix }) {
            return parent.appendingPathComponent(exact)
        }
        let candidates = names.filter { $0.lowercased().hasPrefix(prefix) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        func isDir(_ n: String) -> Bool {
            var d: ObjCBool = false
            return fileManager.fileExists(atPath: parent.appendingPathComponent(n).path, isDirectory: &d) && d.boolValue
        }
        guard let pick = candidates.first(where: isDir) ?? candidates.first else { return url }
        return parent.appendingPathComponent(pick)
    }

    /// Expand and complete; returns the directory to load, or `nil` if there is none.
    /// An archive RO can browse, or a path inside one (`~/x.zip/docs`), counts as a
    /// directory; whether the path exists in the archive is checked when it is loaded.
    public static func resolve(_ input: String, relativeTo base: URL?,
                               home: URL = FileManager.default.homeDirectoryForCurrentUser,
                               fileManager: FileManager = .default) -> URL? {
        let expanded = expand(input, relativeTo: base, home: home)
        if ArchiveReader.isInsideArchive(expanded) { return expanded.standardizedFileURL }
        let url = complete(expanded, fileManager: fileManager)
        if ArchiveReader.isInsideArchive(url) { return url.standardizedFileURL }
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else { return nil }
        return url.standardizedFileURL
    }
}
