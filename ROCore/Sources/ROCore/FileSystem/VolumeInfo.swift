import Foundation

/// Capacity of the volume a path lives on (RO's information text field).
public struct VolumeInfo: Hashable, Sendable {
    public var name: String
    public var url: URL
    public var total: Int64
    public var available: Int64

    public init(name: String, url: URL, total: Int64, available: Int64) {
        self.name = name
        self.url = url
        self.total = total
        self.available = available
    }

    public var used: Int64 { max(0, total - available) }
    public var percentFull: Int { total > 0 ? Int((Double(used) / Double(total) * 100).rounded()) : 0 }

    public static func of(_ url: URL) -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeURLKey, .volumeTotalCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey,
                                         .volumeAvailableCapacityKey]
        guard let v = try? url.resourceValues(forKeys: keys), let total = v.volumeTotalCapacity else { return nil }
        let available = v.volumeAvailableCapacityForImportantUsage ?? Int64(v.volumeAvailableCapacity ?? 0)
        return VolumeInfo(name: v.volumeName ?? url.lastPathComponent, url: v.volume ?? url,
                          total: Int64(total), available: available)
    }
}
