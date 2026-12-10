import Foundation

/// COMPARE: which entries of two listings differ.
///
/// Names match case-insensitively, as in UPDATE (the first of two names that
/// differ only in case wins). An entry differs when
/// - its name is missing on the other side,
/// - the other side has a directory where this side has a file, or vice versa,
/// - both are files (packages count as files) with a different size or a
///   modification date more than a second apart (FAT and network volumes round times).
///
/// Directories present on both sides count as equal: their contents are not
/// compared, so COMPARE stays fast on large trees.
public enum Compare {
    /// Seconds two dates may differ and still count as the same.
    public static let dateTolerance: TimeInterval = 1

    /// The IDs of the entries in `left` and in `right` that differ.
    public static func differences(_ left: [Entry], _ right: [Entry]) -> (left: Set<Entry.ID>, right: Set<Entry.ID>) {
        (differing(left, from: right), differing(right, from: left))
    }

    /// The IDs of the entries in `entries` that differ from `other`.
    public static func differing(_ entries: [Entry], from other: [Entry]) -> Set<Entry.ID> {
        let byName = Dictionary(other.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        return Set(entries.filter { e in
            guard let o = byName[e.name.lowercased()] else { return true }
            return differ(e, o)
        }.map(\.id))
    }

    /// Whether two same-named entries differ (see the type's documentation).
    public static func differ(_ a: Entry, _ b: Entry) -> Bool {
        if a.isFolder != b.isFolder { return true }
        if a.isFolder { return false }
        return a.size != b.size || abs(a.sortDate.timeIntervalSince(b.sortDate)) > dateTolerance
    }
}

extension Workspace {
    /// COMPARE: selects in both panes the entries that differ (see `Compare`).
    /// Replaces both selections; returns the counts per side.
    @discardableResult
    public func compare() -> (left: Int, right: Int) {
        let d = Compare.differences(left.entries, right.entries)
        left.selection = d.left
        right.selection = d.right
        return (d.left.count, d.right.count)
    }
}
