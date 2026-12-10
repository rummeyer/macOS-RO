import SwiftUI
import ROCore

/// Runs buttons, menu items and hotkeys.
extension AppModel {
    func run(_ action: ButtonAction) {
        switch action {
        case .function(let name):
            guard let f = ROFunction(name: name) else {
                workspace.status = ROFunction.dropped.contains(name.lowercased())
                    ? String(ro: "\(name.uppercased()) does not exist on macOS")
                    : String(ro: "Unknown function: \(name)")
                return
            }
            runFunction(f)
        case .command(let command):
            runCommand(command)
        case .none:
            break
        }
    }

    func runFunction(_ f: ROFunction) {
        let side = workspace.activeSide
        let pane = workspace.active
        if f.changesSource && refuseReadOnly(pane) { return }
        switch f {
        case .all: pane.selectAll()
        case .none: pane.selectNone()
        case .toggle: pane.toggleSelection()
        case .parent: parent(side)
        case .lparent: parent(.left)
        case .rparent: parent(.right)
        case .root: root(side)
        case .lroot: root(.left)
        case .rroot: root(.right)
        case .reload: reload(side)
        case .lreload: reload(.left)
        case .rreload: reload(.right)
        case .lactive: activate(.left); focusActivePane()
        case .ractive: activate(.right); focusActivePane()
        case .directory: pane.page = .directory
        case .buffers: pane.page = .buffers
        case .volumes: pane.page = .volumes
        case .change: pane.sort = pane.sort.cycled(); workspace.status = pane.sort.key.sortedMessage
        case .copy: copySelection(move: false, askNames: false)
        case .copyas: copySelection(move: false, askNames: true)
        case .move: copySelection(move: true, askNames: false)
        case .moveas: copySelection(move: true, askNames: true)
        case .delete: deleteSelection()
        case .rename: renameSelection()
        case .makedir: makeDirectory(load: false)
        case .mdload: makeDirectory(load: true)
        case .dup: duplicateSelection()
        case .touch: touch()
        case .setdate: setDate()
        case .action: action(pane.selectedEntries)
        case .listarc: archive(extract: false)
        case .unarc: archive(extract: true)
        case .quicklook: quickLook()
        case .terminal: openTerminal()
        case .reveal: reveal()
        case .front: front()
        case .byname: selectByName()
        case .update: selectUpdates()
        case .compare: compare()
        case .bytes: bytes()
        case .fit: fit()
        case .info: info()
        case .disk: disk()
        case .protect: protect()
        case .tags: editTags()
        case .lcopy: copyPaneToTarget()
        case .lswap: swapPanes()
        case .lfold: toggleFold()
        case .current: current()
        case .help: help()
        case .quit: system.quit()
        case .about: system.about()
        }
    }
}

extension SortKey {
    /// Status bar text after CHANGE.
    var sortedMessage: String {
        switch self {
        case .name: String(ro: "Sorted by name")
        case .size: String(ro: "Sorted by size")
        case .date: String(ro: "Sorted by date")
        case .type: String(ro: "Sorted by type")
        }
    }
}
