import Foundation

/// One line in a directory listing.
public struct Entry: Identifiable, Hashable, Sendable {
    /// Names are unique within a directory, so the name is the identity.
    public var id: String { name }

    public let url: URL
    public let name: String
    /// True for real directories and for packages (`.app`, …).
    public let isDirectory: Bool
    public let isPackage: Bool
    public let isSymlink: Bool
    public let isHidden: Bool
    /// File size in bytes; `nil` for directories.
    public let size: Int64?
    public let modified: Date?
    public let tags: [String]

    public init(url: URL, name: String? = nil, isDirectory: Bool, isPackage: Bool = false,
                isSymlink: Bool = false, isHidden: Bool = false, size: Int64? = nil,
                modified: Date? = nil, tags: [String] = []) {
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isSymlink = isSymlink
        self.isHidden = isHidden
        self.size = size
        self.modified = modified
        self.tags = tags
    }

    /// A directory that RO enters on double-click (packages are treated as files).
    public var isFolder: Bool { isDirectory && !isPackage }

    // Non-optional values for sorting and table columns.
    public var sortSize: Int64 { size ?? -1 }
    public var sortDate: Date { modified ?? .distantPast }
    public var fileExtension: String { url.pathExtension.lowercased() }
    public var tagText: String { tags.joined(separator: ", ") }
}
