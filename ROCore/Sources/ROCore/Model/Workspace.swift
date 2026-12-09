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

    /// Runs a pane operation and puts any error into the status bar.
    public func perform(_ operation: () async throws -> Void) async {
        do { try await operation() } catch { status = Self.message(for: error) }
    }

    public static func message(for error: Error) -> String {
        let ns = error as NSError
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlying.domain == NSPOSIXErrorDomain {
            let path = (ns.userInfo[NSFilePathErrorKey] as? String).map { " (\($0))" } ?? ""
            return (String(validatingCString: strerror(Int32(underlying.code))) ?? ns.localizedDescription) + path
        }
        return ns.localizedDescription
    }
}
