import Foundation

public struct FileOpOptions: Sendable {
    public var overwrite: OverwritePolicy = .verify
    public var keepDates = true
    public var keepAttributes = true
    public var verify = false
    /// Delete moves to the Trash; also used when a replaced item has to go.
    public var toTrash = true

    public init() {}

    public init(_ config: ROConfig) {
        overwrite = config.copy.overwrite
        keepDates = config.copy.keepDates
        keepAttributes = config.copy.keepAttributes
        verify = config.copy.verify
        toTrash = config.delete.toTrash
    }
}

public struct FileOpProgress: Sendable, Equatable {
    public var totalFiles = 0
    public var totalBytes: Int64 = 0
    public var doneFiles = 0
    public var doneBytes: Int64 = 0
    /// Name of the item being processed.
    public var current = ""

    public init() {}

    public var fraction: Double {
        if totalBytes > 0 { return min(1, Double(doneBytes) / Double(totalBytes)) }
        if totalFiles > 0 { return min(1, Double(doneFiles) / Double(totalFiles)) }
        return 0
    }
}

/// A destination that already exists.
public struct Conflict: Sendable {
    public let source: URL
    public let destination: URL
    public let sourceDate: Date?
    public let destinationDate: Date?
    public let sourceSize: Int64
    public let destinationSize: Int64
}

public enum ConflictDecision: Sendable { case replace, skip, replaceAll, skipAll, abort }
public enum ErrorDecision: Sendable { case skip, retry, abort }

public struct FileOpFailure: Sendable {
    public let url: URL
    public let message: String
}

/// How the UI is asked and told; called from the operation's task.
public struct FileOpHandlers: Sendable {
    public var progress: @Sendable (FileOpProgress) -> Void
    public var conflict: @Sendable (Conflict) async -> ConflictDecision
    public var error: @Sendable (FileOpFailure) async -> ErrorDecision

    public init(progress: @escaping @Sendable (FileOpProgress) -> Void = { _ in },
                conflict: @escaping @Sendable (Conflict) async -> ConflictDecision = { _ in .skip },
                error: @escaping @Sendable (FileOpFailure) async -> ErrorDecision = { _ in .skip }) {
        self.progress = progress
        self.conflict = conflict
        self.error = error
    }
}

public struct FileOpResult: Sendable, Equatable {
    public var done = 0
    public var skipped = 0
    public var failed = 0
    public var cancelled = false
    /// Top-level sources that were fully processed (to deselect them).
    public var completed: [URL] = []
    /// Why the operation could not start or finish, if not because of single items.
    public var error: String?

    public init() {}

    public var summary: String {
        var parts = [L10n.text("%lld done", done)]
        if skipped > 0 { parts.append(L10n.text("%lld skipped", skipped)) }
        if failed > 0 { parts.append(L10n.text("%lld failed", failed)) }
        if cancelled { parts.append(L10n.text("cancelled")) }
        if let error { parts.append(error) }
        return parts.joined(separator: ", ")
    }
}

public struct FileOpError: LocalizedError, Sendable, CustomStringConvertible {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
    /// So the status bar shows the message, not "The operation couldn't be completed".
    public var errorDescription: String? { message }
}

/// Size of a set of items, recursively (BYTES, FIT, progress totals).
public struct Measurement: Sendable, Equatable {
    public var files = 0
    public var dirs = 0
    public var bytes: Int64 = 0
    public init() {}
}

extension FileOperations {
    /// `Measurement` by a name that does not clash with Foundation's.
    public typealias Totals = Measurement
}
