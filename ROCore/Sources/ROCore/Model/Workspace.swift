import Foundation
import Observation

/// The two panes, which one is active (source) and the status line.
@MainActor @Observable
public final class Workspace {
    public let left: Pane
    public let right: Pane
    public var activeSide: Side = .left
    /// RO's status bar text.
    public var status: String = ""

    public init(left: Pane = Pane(side: .left), right: Pane = Pane(side: .right)) {
        self.left = left
        self.right = right
    }

    public func pane(_ side: Side) -> Pane { side == .left ? left : right }
    public var active: Pane { pane(activeSide) }
    public var target: Pane { pane(activeSide.other) }

    public func toggleActive() { activeSide = activeSide.other }

    /// LSWAP: the two panes exchange their directories.
    public func swapDirectories() async throws {
        guard let l = left.url, let r = right.url else { return }
        try await left.load(r)
        try await right.load(l)
    }

    /// LCOPY: the target pane loads the active pane's directory.
    public func copyDirectoryToTarget() async throws {
        guard let url = active.url else { return }
        try await target.load(url)
    }

    /// Runs a pane operation and puts any error into the status bar.
    public func perform(_ operation: () async throws -> Void) async {
        do { try await operation() } catch { status = Self.message(for: error) }
    }

    public static func message(for error: Error) -> String { Format.error(error) }
}
