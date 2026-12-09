import SwiftUI
import ROCore

/// Glue between ROCore and the views: owns the workspace and starts operations.
@MainActor @Observable
final class AppModel {
    let workspace = Workspace()
    /// Bumped to move keyboard focus to the active pane's list.
    private(set) var focusToken = 0

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        Task {
            await load(.left, home)
            await load(.right, home.appendingPathComponent("Downloads"))
            focusActivePane()
        }
    }

    var active: Pane { workspace.active }

    func focusActivePane() { focusToken += 1 }

    func activate(_ side: Side) {
        workspace.activeSide = side
    }

    func load(_ side: Side, _ url: URL) async {
        let pane = workspace.pane(side)
        await workspace.perform { try await pane.load(url) }
    }

    func parent(_ side: Side) {
        let pane = workspace.pane(side)
        Task { await workspace.perform { try await pane.parent() } }
    }

    func root(_ side: Side) {
        let pane = workspace.pane(side)
        Task { await workspace.perform { try await pane.root() } }
    }

    func reload(_ side: Side) {
        let pane = workspace.pane(side)
        Task { await workspace.perform { try await pane.reload() } }
    }

    func reloadBoth() {
        reload(.left)
        reload(.right)
    }

    func go(_ side: Side, to url: URL) {
        Task { await load(side, url) }
    }

    /// Path field input: returns false if the path does not resolve.
    @discardableResult
    func enterPath(_ side: Side, _ text: String) -> Bool {
        let pane = workspace.pane(side)
        guard let url = PathResolver.resolve(text, relativeTo: pane.url) else {
            workspace.status = "Directory not found: \(text)"
            return false
        }
        go(side, to: url)
        return true
    }

    /// Double-click / Return on an entry.
    func open(_ side: Side, _ entry: Entry, enterPackages: Bool = false) {
        if entry.isFolder || (enterPackages && entry.isDirectory) {
            go(side, to: entry.url)
        } else {
            NSWorkspace.shared.open(entry.url)
        }
    }

    func toggleHidden() {
        let value = !workspace.left.showHidden
        workspace.left.showHidden = value
        workspace.right.showHidden = value
        reloadBoth()
    }

    /// Keys pressed while a list has focus. Returns true if handled.
    func handleKey(_ event: NSEvent, side: Side) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let pane = workspace.pane(side)
        switch event.keyCode {
        case KeyCode.returnKey, KeyCode.enter:
            guard mods.isEmpty || mods == .option, pane.page == .directory,
                  let entry = pane.selectedEntries.first else { return false }
            open(side, entry, enterPackages: mods == .option)
            return true
        case KeyCode.delete where mods.isEmpty:
            guard pane.page == .directory else { return false }
            parent(side)
            return true
        case KeyCode.tab where mods.isEmpty || mods == .shift,
             KeyCode.grave where mods.isEmpty,
             KeyCode.isoSection where mods.isEmpty:
            switchActive()
            return true
        default:
            return false
        }
    }

    func switchActive() {
        workspace.toggleActive()
        focusToken += 1
    }
}

enum KeyCode {
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let tab: UInt16 = 48
    static let delete: UInt16 = 51
    static let grave: UInt16 = 50      // ` on ANSI keyboards
    static let isoSection: UInt16 = 10 // ^ on German (ISO) keyboards, above Tab
    static let space: UInt16 = 49
}

extension ListColumn {
    static let defaultColumns: [ListColumn] = [.name, .size, .date, .time, .tags]
}
