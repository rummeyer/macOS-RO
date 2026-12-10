import Foundation

/// Text for the information field and status bar.
public enum Format {
    /// RO's list date on the Amiga: "22.Nov 95" (English month names).
    public static func amigaDate(_ d: Date, timeZone: TimeZone = .current) -> String {
        amiga("dd.MMM yy", timeZone).string(from: d)
    }

    /// RO's list time on the Amiga: "18:36:54".
    public static func amigaTime(_ d: Date, timeZone: TimeZone = .current) -> String {
        amiga("HH:mm:ss", timeZone).string(from: d)
    }

    /// The status bar clock in AmigaDOS style: "Friday 24-Nov-95 00:49".
    public static func amigaClock(_ d: Date, day: Bool = true, date: Bool = true, time: Bool = true,
                                  seconds: Bool = false, timeZone: TimeZone = .current) -> String {
        var parts: [String] = []
        if day { parts.append("EEEE") }
        if date { parts.append("dd-MMM-yy") }
        if time { parts.append(seconds ? "HH:mm:ss" : "HH:mm") }
        return parts.isEmpty ? "" : amiga(parts.joined(separator: " "), timeZone).string(from: d)
    }

    private static func amiga(_ format: String, _ timeZone: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = format
        return f
    }

    public static func bytes(_ n: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: n)
    }

    public static func volume(_ v: VolumeInfo?) -> String {
        guard let v else { return L10n.text("No Directory") }
        return L10n.text("%@  %lld%% full, %@ free, %@ in use", v.name, v.percentFull, bytes(v.available), bytes(v.used))
    }

    /// The Volumes page: "75%  250 GB free".
    public static func volumeDetail(_ v: VolumeInfo) -> String {
        L10n.text("%lld%%  %@ free", v.percentFull, bytes(v.available))
    }

    /// "1 file", "3 files" – in English; translated for the nouns that are in
    /// Localizable.strings ("%lld file", "%lld files", …).
    public static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        L10n.count(n, one: "%lld \(singular)", other: "%lld \(plural)")
    }

    public static func selection(dirs: Int, files: Int, bytes n: Int64?) -> String {
        var parts: [String] = []
        if dirs > 0 { parts.append(count(dirs, "dir", "dirs")) }
        if files > 0 { parts.append(count(files, "file", "files")) }
        if let n { parts.append(bytes(n)) }
        return L10n.text("%@ selected", parts.joined(separator: ", "))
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
