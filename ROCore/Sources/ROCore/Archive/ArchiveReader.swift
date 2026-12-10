import Darwin
import Foundation

/// Where a pane is inside an archive: the archive file, the directory in it,
/// and the archive's contents.
public struct ArchiveLocation: Hashable, Sendable {
    /// The archive file on disk.
    public let file: URL
    /// The directory inside the archive ("" = its root).
    public let inner: String
    public let tree: ArchiveTree
    /// Size and date of the file when it was listed; a change lists it again.
    let stamp: ArchiveReader.Stamp?

    /// The pane's URL: the archive's path followed by the directory inside it.
    public var url: URL { ArchiveReader.url(file, inner) }

    /// The path inside the archive of an entry shown in the pane.
    public func path(of name: String) -> String { inner.isEmpty ? name : inner + "/" + name }

    /// The path inside the archive of a URL below the archive; nil if it is not.
    public func path(of url: URL) -> String? {
        let base = file.standardizedFileURL.path
        let p = url.standardizedFileURL.path
        guard p.hasPrefix(base + "/") else { return nil }
        return String(p.dropFirst(base.count + 1))
    }
}

/// Lists and extracts archives with bsdtar (`/usr/bin/tar`, libarchive), which
/// reads zip, tar (plain, gzip, bzip2, xz) and 7z. Read-only: nothing here
/// changes an archive.
public enum ArchiveReader {
    public static let tool = URL(fileURLWithPath: "/usr/bin/tar")

    /// File name endings of the archives RO can enter, longest first.
    public static let extensions = ["tar.bz2", "tar.gz", "tar.xz", "tbz2", "tbz", "tgz", "txz", "tar", "zip", "7z"]

    /// True if the name says it is an archive RO can browse.
    public static func isBrowsable(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return extensions.contains { name.hasSuffix("." + $0) && name.count > $0.count + 1 }
    }

    /// Splits a URL below an archive file into the archive and the path inside
    /// it: `~/x.zip/docs` → (`~/x.zip`, "docs"). The archive itself gives "".
    /// Nil for real directories and files, and for paths that do not exist.
    public static func split(_ url: URL) -> (archive: URL, inner: String)? {
        let url = url.standardizedFileURL
        var components = url.pathComponents
        var inner: [String] = []
        while components.count > 1 {
            let candidate = URL(fileURLWithPath: NSString.path(withComponents: components))
            var st = stat()
            if stat(candidate.path, &st) == 0 {
                guard st.st_mode & S_IFMT == S_IFREG, isBrowsable(candidate) else { return nil }
                return (candidate.standardizedFileURL, inner.reversed().joined(separator: "/"))
            }
            inner.append(components.removeLast())
        }
        return nil
    }

    /// True if `url` is an archive or lies inside one (and so cannot be written to).
    public static func isInsideArchive(_ url: URL) -> Bool { split(url) != nil }

    static func url(_ file: URL, _ inner: String) -> URL {
        inner.isEmpty ? file.standardizedFileURL
            : file.appendingPathComponent(inner, isDirectory: false).standardizedFileURL
    }

    struct Stamp: Hashable, Sendable {
        var size: Int64
        var modified: Double
    }

    static func stamp(of file: URL) -> Stamp? {
        var st = stat()
        guard stat(file.path, &st) == 0 else { return nil }
        return Stamp(size: Int64(st.st_size),
                     modified: Double(st.st_mtimespec.tv_sec) + Double(st.st_mtimespec.tv_nsec) / 1e9)
    }

    // MARK: Listing

    /// Reads the contents of an archive.
    public static func list(_ file: URL) throws -> ArchiveTree {
        let out = try run(["--format=mtree", "--options=!all,type,size,time,link", "-cf", "-", "@" + file.path],
                          file: file)
        return ArchiveTree(MtreeParser.parse(String(decoding: out, as: UTF8.self)))
    }

    /// The location for a URL below an archive; `cached` is reused if the
    /// archive did not change since it was listed.
    public static func locate(_ url: URL, cached: ArchiveLocation? = nil) throws -> ArchiveLocation? {
        guard let (file, inner) = split(url) else { return nil }
        let stamp = stamp(of: file)
        let tree: ArchiveTree
        if let cached, cached.file == file, cached.stamp == stamp {
            tree = cached.tree
        } else {
            tree = try list(file)
        }
        guard tree.isDirectory(inner) else {
            throw FileOpError(L10n.text("%@ is not a directory in %@", inner, file.lastPathComponent))
        }
        return ArchiveLocation(file: file, inner: inner, tree: tree, stamp: stamp)
    }

    /// The entries of the location's directory, as the pane shows them.
    public static func entries(_ location: ArchiveLocation, showHidden: Bool) -> [Entry] {
        (location.tree.contents(of: location.inner) ?? []).compactMap { item in
            let hidden = item.name.hasPrefix(".")
            if hidden && !showHidden { return nil }
            return Entry(url: url(location.file, item.path).standardizedFileURL, name: item.name,
                         isDirectory: item.isDirectory, isSymlink: item.kind == .link, isHidden: hidden,
                         size: item.isDirectory ? nil : item.size ?? 0, modified: item.modified)
        }
    }

    // MARK: Extracting

    /// Extracts entries (files and whole directories) into `directory`, with
    /// their paths inside the archive: "docs/a.txt" becomes `directory/docs/a.txt`.
    public static func extract(_ file: URL, paths: [String], to directory: URL) throws {
        guard !paths.isEmpty else { return }
        _ = try run(["-xf", file.path, "-C", directory.path, "--"] + paths.map(pattern), file: file)
    }

    /// bsdtar takes names as patterns: `*`, `?`, `[` and `\` are escaped.
    static func pattern(_ path: String) -> String {
        var s = ""
        for ch in path {
            if "*?[\\".contains(ch) { s.append("\\") }
            s.append(ch)
        }
        return s
    }

    /// Runs bsdtar and returns its output; throws with its first error line.
    private static func run(_ arguments: [String], file: URL) throws -> Data {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        // Errors go to a file: a second pipe could fill up or stay open.
        let errURL = FileManager.default.temporaryDirectory.appendingPathComponent("RO-tar-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: errURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: errURL) }
        let errHandle = try FileHandle(forWritingTo: errURL)
        defer { try? errHandle.close() }
        let out = Pipe()
        process.standardOutput = out
        process.standardError = errHandle
        do {
            try process.run()
        } catch {
            throw FileOpError(L10n.text("Cannot read archive %@: %@", file.lastPathComponent, error.localizedDescription))
        }
        try? out.fileHandleForWriting.close()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = (try? String(contentsOf: errURL, encoding: .utf8)) ?? ""
            let lines = text.split(separator: "\n").map {
                $0.hasPrefix("tar: ") ? String($0.dropFirst(5)) : String($0)
            }
            let detail = lines.first { !$0.hasPrefix("Error exit delayed") } ?? "exit \(process.terminationStatus)"
            throw FileOpError(L10n.text("Cannot read archive %@: %@", file.lastPathComponent, detail))
        }
        return data
    }
}
