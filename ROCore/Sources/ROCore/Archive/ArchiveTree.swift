import Foundation

/// One entry of an archive: a file, a directory (stored or implied by the
/// paths below it), or a symbolic link.
public struct ArchiveItem: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable { case file, directory, link, other }

    /// The path inside the archive, without `./`, leading or trailing slashes ("docs/readme.md").
    public var path: String
    public var kind: Kind
    /// Size in bytes; nil for directories.
    public var size: Int64?
    public var modified: Date?
    public var linkTarget: String?

    public init(path: String, kind: Kind, size: Int64? = nil, modified: Date? = nil, linkTarget: String? = nil) {
        self.path = path
        self.kind = kind
        self.size = size
        self.modified = modified
        self.linkTarget = linkTarget
    }

    public var name: String { path.split(separator: "/").last.map(String.init) ?? path }
    public var isDirectory: Bool { kind == .directory }
}

/// The contents of an archive as a tree of directories, built from a flat
/// listing. Directories that only appear in paths ("a/b/c.txt" without an
/// entry for "a/b") are added.
public struct ArchiveTree: Hashable, Sendable {
    /// Every item by path; the root ("") is not an item.
    public private(set) var items: [String: ArchiveItem] = [:]
    /// The paths of the direct children of each directory ("" = root).
    private var children: [String: [String]] = ["": []]

    public init(_ list: [ArchiveItem]) {
        for item in list { add(item) }
    }

    /// Number of entries (files, links and directories).
    public var count: Int { items.count }

    private mutating func add(_ item: ArchiveItem) {
        let path = item.path
        guard !path.isEmpty else { return }
        if let old = items[path] {
            // A later entry wins, except that a directory stays a directory.
            if old.isDirectory && !item.isDirectory { return }
            items[path] = item
            return
        }
        let parent = Self.parent(of: path)
        if !parent.isEmpty, items[parent] == nil {
            add(ArchiveItem(path: parent, kind: .directory))
        }
        items[path] = item
        children[parent, default: []].append(path)
        if item.isDirectory, children[path] == nil { children[path] = [] }
    }

    static func parent(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }

    /// True for the root and for every directory in the archive.
    public func isDirectory(_ path: String) -> Bool {
        path.isEmpty || items[path]?.isDirectory == true
    }

    /// The items directly in a directory; nil if `path` is not a directory.
    public func contents(of path: String) -> [ArchiveItem]? {
        guard isDirectory(path) else { return nil }
        return (children[path] ?? []).compactMap { items[$0] }
    }

    /// Files, directories and bytes of the items, counted recursively (BYTES, FIT).
    public func measure(_ paths: [String]) -> Measurement {
        var m = Measurement()
        func walk(_ path: String) {
            guard let item = items[path] else { return }
            if item.isDirectory {
                m.dirs += 1
                for child in children[path] ?? [] { walk(child) }
            } else {
                m.files += 1
                m.bytes += item.size ?? 0
            }
        }
        for p in paths { walk(p) }
        return m
    }
}

/// Reads the mtree listing that bsdtar writes for an archive
/// (`tar --format=mtree -cf - @archive`): one line per entry, the path with
/// unusual characters as `\ooo` octal escapes, then `key=value` pairs.
/// Unlike `tar -tv`, it does not depend on the locale and keeps names with
/// spaces, newlines and `->` intact.
public enum MtreeParser {
    public static func parse(_ text: String) -> [ArchiveItem] {
        var result: [ArchiveItem] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard let first = fields.first, !first.hasPrefix("#"), first != "/set", first != "/unset" else { continue }
            guard let path = normalize(decode(String(first))) else { continue }
            var values: [String: String] = [:]
            for field in fields.dropFirst() {
                guard let eq = field.firstIndex(of: "=") else { continue }
                values[String(field[..<eq])] = String(field[field.index(after: eq)...])
            }
            let kind: ArchiveItem.Kind = switch values["type"] {
            case "dir": .directory
            case "link": .link
            case "file", nil: .file
            default: .other
            }
            let size = kind == .directory ? nil : Int64(values["size"] ?? "0") ?? 0
            let modified = values["time"].flatMap(Double.init).map { Date(timeIntervalSince1970: $0) }
            result.append(ArchiveItem(path: path, kind: kind, size: size, modified: modified,
                                      linkTarget: values["link"].map(decode)))
        }
        return result
    }

    /// Undoes mtree's escapes: `\ooo` is a byte in octal, `\\` a backslash.
    static func decode(_ s: String) -> String {
        guard s.contains("\\") else { return s }
        var bytes: [UInt8] = []
        let u = Array(s.utf8)
        var i = 0
        while i < u.count {
            if u[i] == UInt8(ascii: "\\"), let value = octal(u, from: i + 1) {
                bytes.append(value)
                i += 4
            } else if u[i] == UInt8(ascii: "\\"), i + 1 < u.count, u[i + 1] == UInt8(ascii: "\\") {
                bytes.append(UInt8(ascii: "\\"))
                i += 2
            } else {
                bytes.append(u[i])
                i += 1
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func octal(_ u: [UInt8], from start: Int) -> UInt8? {
        guard start + 3 <= u.count else { return nil }
        var value = 0
        for b in u[start..<start + 3] {
            guard b >= UInt8(ascii: "0"), b <= UInt8(ascii: "7") else { return nil }
            value = value * 8 + Int(b - UInt8(ascii: "0"))
        }
        return value <= 255 ? UInt8(value) : nil
    }

    /// "./docs/", "/docs" → "docs"; nil for the root and for paths with "..".
    static func normalize(_ path: String) -> String? {
        let parts = path.split(separator: "/").filter { $0 != "." }
        guard !parts.isEmpty, !parts.contains("..") else { return nil }
        return parts.joined(separator: "/")
    }
}
