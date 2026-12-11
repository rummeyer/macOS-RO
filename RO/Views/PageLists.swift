import AppKit
import SwiftUI
import ROCore

/// Buffers page: the path history of a pane.
struct BuffersList: View {
    let pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        PageTable(rows: pane.history.map { PageTable.Row(url: $0, title: Format.path($0), detail: "", icon: nil) },
                  theme: theme) { url in model.go(pane.side, to: url) }
    }
}

/// Volumes page: mounted volumes.
struct VolumesList: View {
    let pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    private var volumes: [VolumeInfo] {
        _ = model.volumesVersion // refresh on mount/unmount
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? [])
            .compactMap(VolumeInfo.of)
    }

    var body: some View {
        PageTable(rows: volumes.map { v in
            PageTable.Row(url: v.url, title: v.name, detail: Format.volumeDetail(v),
                          icon: NSWorkspace.shared.icon(forFile: v.url.path))
        }, theme: theme) { url in model.go(pane.side, to: url) }
    }
}

/// A simple list of directories for the Buffers and Volumes pages, with the
/// same table, fonts and scrollbars as the directory listview. Double-click
/// or Return loads the entry.
struct PageTable: NSViewRepresentable {
    struct Row: Equatable {
        var url: URL
        var title: String
        var detail: String
        var icon: NSImage?
    }

    let rows: [Row]
    let theme: Theme
    let open: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> ROScrollView {
        let table = PageTableView()
        table.headerView = nil
        table.allowsEmptySelection = true
        table.rowHeight = 20
        table.intercellSpacing = NSSize(width: 6, height: 0)
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (id, width) in [("title", 200.0), ("detail", 150.0)] {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.width = width
            table.addTableColumn(col)
        }
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.openClicked(_:))
        table.onReturn = { [weak coordinator = context.coordinator] in coordinator?.openSelected() }
        context.coordinator.table = table
        let scroll = ROScrollView()
        scroll.documentView = table
        return scroll
    }

    func updateNSView(_ scroll: ROScrollView, context: Context) {
        let c = context.coordinator
        c.parent = self
        scroll.retro = theme.bevels
        scroll.gadTools = theme.gadTools
        scroll.retroBackground = theme.backgroundPen
        guard let table = c.table else { return }
        let themeChanged = c.themeID != theme.id
        if rows.map({ [$0.url.path, $0.title, $0.detail] }) != c.rows.map({ [$0.url.path, $0.title, $0.detail] }) || themeChanged {
            c.rows = rows
            c.themeID = theme.id
            table.backgroundColor = NSColor(theme.paneBackground)
            table.usesAlternatingRowBackgroundColors = theme.alternatingRows
            table.style = theme.bevels ? .plain : .inset
            table.reloadData()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: PageTable
        weak var table: PageTableView?
        var rows: [Row] = []
        var themeID = ""

        init(_ parent: PageTable) { self.parent = parent }

        func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let tableColumn, row < rows.count else { return nil }
            let theme = parent.theme
            let isTitle = tableColumn.identifier.rawValue == "title"
            let cell = (tableView.makeView(withIdentifier: tableColumn.identifier, owner: nil) as? FileCell)
                ?? FileCell(identifier: tableColumn.identifier, withIcon: isTitle)
            let r = rows[row]
            cell.textField?.stringValue = isTitle ? r.title : r.detail
            cell.textField?.font = theme.listNSFont
            cell.textField?.alignment = isTitle ? .left : .right
            cell.setTextColor(NSColor(isTitle ? theme.fileForeground : theme.secondaryForeground), selected: theme.fillTextPen)
            if isTitle {
                if theme.retroIcons {
                    // Volumes get RO's drive image, directories (Buffers) its drawer.
                    cell.imageView?.image = r.icon == nil ? RetroIcons.drawer(theme) : RetroIcons.volume(theme)
                    cell.imageView?.isHidden = false
                } else {
                    cell.imageView?.image = theme.showsIcons ? r.icon : nil
                    cell.imageView?.isHidden = !theme.showsIcons || r.icon == nil
                }
            }
            return cell
        }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            guard let color = parent.theme.selectionBackground else { return nil }
            let view = ThemedRowView()
            view.selectionColor = NSColor(color)
            return view
        }

        @objc func openClicked(_ sender: NSTableView) {
            let row = sender.clickedRow
            if row >= 0, row < rows.count { parent.open(rows[row].url) }
        }

        func openSelected() {
            guard let row = table?.selectedRow, row >= 0, row < rows.count else { return }
            parent.open(rows[row].url)
        }
    }
}

final class PageTableView: NSTableView {
    var onReturn: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 { onReturn?(); return }
        super.keyDown(with: event)
    }
}
