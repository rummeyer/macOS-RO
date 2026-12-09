import Darwin
import Foundation

/// POSIX permissions as RO's PROTECT shows them: `rwxr-xr-x`.
public struct Permissions: Hashable, Sendable {
    public var mode: UInt16

    public init(mode: UInt16) { self.mode = mode & 0o7777 }

    /// Parses `rwxr-xr-x` (9 characters, `-` = off) or an octal number like `755`.
    public init?(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        if let octal = UInt16(t, radix: 8), t.count <= 4 { self.init(mode: octal); return }
        let chars = Array(t)
        guard chars.count == 9 else { return nil }
        let expected: [Character] = ["r", "w", "x", "r", "w", "x", "r", "w", "x"]
        var m: UInt16 = 0
        for (i, c) in chars.enumerated() {
            if c == expected[i] { m |= 1 << (8 - i) } else if c != "-" { return nil }
        }
        self.init(mode: m)
    }

    public var string: String {
        let letters: [Character] = ["r", "w", "x"]
        return String((0..<9).map { i in mode & (1 << (8 - i)) != 0 ? letters[i % 3] : "-" })
    }

    public var octal: String { String(mode & 0o777, radix: 8) }

    public static func of(_ url: URL) -> Permissions? {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return nil }
        return Permissions(mode: UInt16(st.st_mode))
    }
}

extension FileOperations {
    public static func setPermissions(_ p: Permissions, of url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: Int(p.mode & 0o777)], ofItemAtPath: url.path)
    }

    /// The Finder's "Locked" flag (user immutable).
    public static func isLocked(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isUserImmutableKey]).isUserImmutable) ?? false
    }

    public static func setLocked(_ locked: Bool, _ url: URL) throws {
        var u = url
        var v = URLResourceValues()
        v.isUserImmutable = locked
        try u.setResourceValues(v)
    }

    public static func tags(of url: URL) -> [String] {
        (try? url.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
    }

    public static func setTags(_ tags: [String], of url: URL) throws {
        var u = url
        var v = URLResourceValues()
        v.tagNames = tags
        try u.setResourceValues(v)
    }

    /// Splits "Red, Work ,  Blue" into tags.
    public static func parseTags(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}
