import Foundation

/// Text for the information field and status bar.
public enum Format {
    public static func bytes(_ n: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: n)
    }

    public static func volume(_ v: VolumeInfo?) -> String {
        guard let v else { return "No Directory" }
        return "\(v.name)  \(v.percentFull)% full, \(bytes(v.available)) free, \(bytes(v.used)) in use"
    }

    /// "1 file", "3 files".
    public static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        n == 1 ? "1 \(singular)" : "\(n) \(plural)"
    }

    public static func selection(dirs: Int, files: Int, bytes n: Int64?) -> String {
        var parts: [String] = []
        if dirs > 0 { parts.append(count(dirs, "dir", "dirs")) }
        if files > 0 { parts.append(count(files, "file", "files")) }
        if let n { parts.append(bytes(n)) }
        return parts.joined(separator: ", ") + " selected"
    }

    /// Path for display: the home directory becomes `~`.
    public static func path(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        let p = url.standardizedFileURL.path
        let h = home.standardizedFileURL.path
        if p == h { return "~" }
        if p.hasPrefix(h + "/") { return "~" + p.dropFirst(h.count) }
        return p
    }

    /// A short, readable message for a file system error.
    public static func error(_ error: Error) -> String {
        let ns = error as NSError
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlying.domain == NSPOSIXErrorDomain {
            let path = (ns.userInfo[NSFilePathErrorKey] as? String).map { " (\($0))" } ?? ""
            return (String(validatingCString: strerror(Int32(underlying.code))) ?? ns.localizedDescription) + path
        }
        return ns.localizedDescription
    }
}
