import Foundation

public enum SortKey: String, Codable, CaseIterable, Sendable {
    case name, size, date, type
}

public enum SortDirection: String, Codable, CaseIterable, Sendable {
    case ascending, descending
}

/// Where directories go in a listing (RO's FIRSTLEFT/FIRSTRIGHT).
public enum FirstGroup: String, Codable, CaseIterable, Sendable {
    case dirs, files, mixed
}

public struct SortSpec: Codable, Hashable, Sendable {
    public var key: SortKey
    public var order: SortDirection
    public var first: FirstGroup

    public init(key: SortKey = .name, order: SortDirection = .ascending, first: FirstGroup = .dirs) {
        self.key = key
        self.order = order
        self.first = first
    }

    /// Next sort key, used by the CHANGE function.
    public func cycled() -> SortSpec {
        let all = SortKey.allCases
        let next = all[(all.firstIndex(of: key)! + 1) % all.count]
        return SortSpec(key: next, order: order, first: first)
    }

    public func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted(by: areInIncreasingOrder)
    }

    public func areInIncreasingOrder(_ a: Entry, _ b: Entry) -> Bool {
        if a.isFolder != b.isFolder {
            switch first {
            case .dirs: return a.isFolder
            case .files: return b.isFolder
            case .mixed: break
            }
        }
        let result: ComparisonResult
        switch key {
        case .name: result = Self.compareNames(a, b)
        case .size: result = a.sortSize == b.sortSize ? Self.compareNames(a, b)
                    : (a.sortSize < b.sortSize ? .orderedAscending : .orderedDescending)
        case .date: result = a.sortDate == b.sortDate ? Self.compareNames(a, b)
                    : (a.sortDate < b.sortDate ? .orderedAscending : .orderedDescending)
        case .type:
            let t = a.fileExtension.compare(b.fileExtension)
            result = t == .orderedSame ? Self.compareNames(a, b) : t
        }
        return order == .ascending ? result == .orderedAscending : result == .orderedDescending
    }

    static func compareNames(_ a: Entry, _ b: Entry) -> ComparisonResult {
        a.name.localizedStandardCompare(b.name)
    }
}
