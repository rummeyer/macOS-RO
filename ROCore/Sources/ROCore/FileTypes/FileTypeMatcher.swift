import Foundation

/// What double-click / ACTION does with a file.
public struct FileTypeMatch: Sendable, Equatable {
    public let name: String
    public let command: String
}

/// Finds the filetype of a file: custom types (pattern + magic) in order, then
/// text or binary by content, `default` for empty or unreadable files.
public struct FileTypeMatcher: Sendable {
    let fileTypes: FileTypes
    let archives: [ArchiveType]
    private let custom: [(Pattern, Magic?, CustomType)]
    private let archivePatterns: [(Pattern, Magic?, ArchiveType)]

    public init(fileTypes: FileTypes, archives: [ArchiveType] = []) {
        self.fileTypes = fileTypes
        self.archives = archives
        custom = fileTypes.custom.map { (Pattern($0.pattern), Magic($0.magic), $0) }
        archivePatterns = archives.map { (Pattern($0.pattern), Magic($0.magic), $0) }
    }

    public init(_ config: ROConfig) {
        self.init(fileTypes: config.fileTypes, archives: config.archiveTypes)
    }

    static let headerSize = 512

    public func match(_ url: URL) -> FileTypeMatch {
        let name = url.lastPathComponent
        let header = Self.header(of: url)
        for (pattern, magic, type) in custom where pattern.matches(name) {
            if let magic {
                guard let header, magic.matches(header) else { continue }
            }
            return FileTypeMatch(name: type.name, command: type.action)
        }
        guard let header, !header.isEmpty else { return FileTypeMatch(name: "Default", command: fileTypes.default) }
        return Self.isText(header)
            ? FileTypeMatch(name: "Text", command: fileTypes.text)
            : FileTypeMatch(name: "Binary", command: fileTypes.binary)
    }

    /// The archive type for LISTARC / UNARC, if any.
    public func archive(_ url: URL) -> ArchiveType? {
        let name = url.lastPathComponent
        var header: Data?? = .none
        for (pattern, magic, type) in archivePatterns where pattern.matches(name) {
            if let magic {
                if header == nil { header = .some(Self.header(of: url)) }
                guard let h = header ?? nil, magic.matches(h) else { continue }
            }
            return type
        }
        return nil
    }

    static func header(of url: URL) -> Data? {
        guard let h = FileHandle(forReadingAtPath: url.path) else { return nil }
        defer { try? h.close() }
        return (try? h.read(upToCount: headerSize)) ?? Data()
    }

    /// Text = valid UTF-8 (a cut-off last character is allowed) without NUL bytes.
    static func isText(_ data: Data) -> Bool {
        if data.contains(0) { return false }
        if String(data: data, encoding: .utf8) != nil { return true }
        // The 512-byte header may end inside a multi-byte character.
        for cut in 1...3 where data.count > cut {
            if String(data: data.dropLast(cut), encoding: .utf8) != nil { return true }
        }
        return false
    }
}
