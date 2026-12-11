import AppKit
import QuickLookUI
import SwiftUI
import UniformTypeIdentifiers
import ROCore

/// The directory listing: an `NSTableView`, so focus, keys, double-click,
/// drag & drop and large folders behave like a real Mac list.
struct FileTable: NSViewRepresentable {
    let pane: Pane
    let model: AppModel
    let theme: Theme
    let columns: [Column]

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> ROScrollView {
        let table = ROTableView()
        table.side = pane.side
        table.model = model
        model.register(table, for: pane.side)
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = true
        table.allowsEmptySelection = true
        table.allowsColumnReordering = true
        table.allowsColumnResizing = true
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.style = .inset
        table.rowHeight = 20
        table.intercellSpacing = NSSize(width: 6, height: 0)
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.doubleClicked(_:))
        table.registerForDraggedTypes([.fileURL])
        table.setDraggingSourceOperationMask([.copy, .move, .generic], forLocal: true)
        table.setDraggingSourceOperationMask([.copy, .move, .generic], forLocal: false)
        table.draggingDestinationFeedbackStyle = .regular
        // As on the Amiga: dragging up or down selects entries; dragging
        // sideways out of the list starts drag & drop.
        table.verticalMotionCanBeginDrag = false
        context.coordinator.table = table
        context.coordinator.configureColumns(columns)

        let scroll = ROScrollView()
        scroll.documentView = table
        context.coordinator.headerView = table.headerView
        return scroll
    }

    func updateNSView(_ scroll: ROScrollView, context: Context) {
        let c = context.coordinator
        c.parent = self
        scroll.retro = theme.bevels
        scroll.gadTools = theme.gadTools
        scroll.retroBackground = theme.backgroundPen
        // MUI listviews have no column titles; sort with CHANGE.
        if let table = c.table, (table.headerView == nil) != theme.bevels {
            table.headerView = theme.bevels ? nil : c.headerView
            scroll.tile()
        }
        if c.columnIDs != columns { c.configureColumns(columns) }
        // Reading these registers the view for updates.
        let entries = pane.entries
        let selection = pane.selection
        let sort = pane.sort
        c.apply(entries: entries, selection: selection, sort: sort, theme: theme)
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: FileTable
        weak var table: ROTableView?
        var entries: [Entry] = []
        var columnIDs: [Column] = []
        var headerView: NSTableHeaderView?
        private var theme: Theme?
        private var updatingSelection = false

        init(_ parent: FileTable) { self.parent = parent }

        /// Date, time and size columns as wide as their longest text in the
        /// user's format (12-hour clocks need "12:59 PM"; "999 bytes").
        func fitDateColumns(_ theme: Theme) {
            guard let table else { return }
            let sample = DateComponents(calendar: .current, year: 2026, month: 12, day: 28, hour: 22, minute: 58).date ?? Date()
            func width(_ text: String) -> CGFloat {
                ceil((text as NSString).size(withAttributes: [.font: theme.listNSFont]).width) + 10
            }
            for col in table.tableColumns {
                switch Column(rawValue: col.identifier.rawValue) {
                case .date: col.width = max(col.minWidth, width(theme.amigaDates ? Format.amigaDate(sample)
                                                                    : sample.formatted(date: .numeric, time: .omitted)))
                case .time: col.width = max(col.minWidth, width(theme.amigaDates ? Format.amigaTime(sample)
                                                                    : sample.formatted(date: .omitted, time: .shortened)))
                case .size: col.width = max(col.minWidth, width(Format.bytes(999)), width(Format.bytes(999_900_000)))
                default: break
                }
            }
            (table as? ROTableView)?.fitNameColumn()
        }

        func configureColumns(_ ids: [Column]) {
            guard let table else { return }
            columnIDs = ids
            for col in table.tableColumns { table.removeTableColumn(col) }
            for id in ids {
                let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id.rawValue))
                col.title = id.title
                switch id {
                case .name: col.width = 260; col.minWidth = 100
                case .size: col.width = 70; col.minWidth = 40
                    col.headerCell.alignment = .right
                case .date: col.width = 80; col.minWidth = 50
                case .time: col.width = 48; col.minWidth = 36
                case .tags: col.width = 80; col.minWidth = 30
                case .kind: col.width = 110; col.minWidth = 40
                }
                if let key = id.sortKey {
                    col.sortDescriptorPrototype = NSSortDescriptor(key: key.rawValue, ascending: true)
                }
                table.addTableColumn(col)
            }
            fitDateColumns(parent.theme)
        }

        func apply(entries new: [Entry], selection: Set<Entry.ID>, sort: SortSpec, theme: Theme) {
            guard let table else { return }
            let themeChanged = self.theme.map { $0.id != theme.id } ?? true
            self.theme = theme
            if new != entries || themeChanged {
                let dirChanged = new.first?.url.deletingLastPathComponent() != entries.first?.url.deletingLastPathComponent()
                entries = new
                table.backgroundColor = NSColor(theme.paneBackground)
                table.usesAlternatingRowBackgroundColors = theme.alternatingRows
                table.gridStyleMask = []
                table.style = theme.bevels ? .plain : .inset
                if themeChanged { fitDateColumns(theme) }
                table.reloadData()
                if dirChanged { table.scrollRowToVisible(0) }
            }
            let rows = IndexSet(entries.indices.filter { selection.contains(entries[$0].id) })
            if rows != table.selectedRowIndexes {
                updatingSelection = true
                table.selectRowIndexes(rows, byExtendingSelection: false)
                updatingSelection = false
                if let first = rows.first { table.scrollRowToVisible(first) }
            }
            let descriptor = NSSortDescriptor(key: sort.key.rawValue, ascending: sort.order == .ascending)
            if table.sortDescriptors.first.map({ $0.key != descriptor.key || $0.ascending != descriptor.ascending }) ?? true {
                updatingSelection = true
                table.sortDescriptors = [descriptor]
                updatingSelection = false
            }
        }

        // MARK: Data source / delegate

        func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let tableColumn, row < entries.count, let column = Column(rawValue: tableColumn.identifier.rawValue),
                  let theme else { return nil }
            let e = entries[row]
            let cell = (tableView.makeView(withIdentifier: tableColumn.identifier, owner: nil) as? FileCell)
                ?? FileCell(identifier: tableColumn.identifier, withIcon: column == .name)
            let text: String
            switch column {
            case .name: text = e.name
            case .size: text = e.isFolder ? "Dir" : e.isPackage ? "Pkg" : Format.bytes(e.size ?? 0)
            case .date: text = e.modified.map { theme.amigaDates ? Format.amigaDate($0) : $0.formatted(date: .numeric, time: .omitted) } ?? ""
            case .time: text = e.modified.map { theme.amigaDates ? Format.amigaTime($0) : $0.formatted(date: .omitted, time: .shortened) } ?? ""
            case .tags: text = e.tagText
            case .kind: text = e.isFolder ? String(localized: "Folder")
                : (UTType(filenameExtension: e.fileExtension)?.localizedDescription ?? String(localized: "Document"))
            }
            cell.textField?.stringValue = text
            if column == .size, e.isFolder, theme.retroIcons {
                // RO's drawer image instead of "Dir".
                let a = NSTextAttachment()
                a.image = RetroIcons.drawer(theme)
                let drawer = NSMutableAttributedString(attachment: a)
                let right = NSMutableParagraphStyle()
                right.alignment = .right
                drawer.addAttribute(.paragraphStyle, value: right, range: NSRange(location: 0, length: drawer.length))
                cell.textField?.attributedStringValue = drawer
            }
            cell.textField?.font = NSFont(theme.listNSFont, bold: column == .name && e.isFolder && theme.boldDirectories)
            cell.setTextColor(column == .name
                ? NSColor(e.isFolder ? theme.directoryForeground : theme.fileForeground)
                : NSColor(theme.secondaryForeground), selected: theme.fillTextPen)
            cell.textField?.alignment = column == .size ? .right : .left
            if column == .name {
                cell.imageView?.image = theme.showsIcons ? Icons.icon(for: e) : nil
                cell.showIcon(theme.showsIcons)
            }
            return cell
        }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            guard let color = theme?.selectionBackground else { return nil }
            let v = ThemedRowView()
            v.selectionColor = NSColor(color)
            return v
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !updatingSelection, let table else { return }
            let ids = Set(table.selectedRowIndexes.compactMap { $0 < entries.count ? entries[$0].id : nil })
            if ids != parent.pane.selection { parent.pane.selection = ids }
            if !ids.isEmpty { parent.model.activate(parent.pane.side) }
            parent.model.followQuickLook(parent.pane)
        }

        func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
            guard !updatingSelection, let d = tableView.sortDescriptors.first,
                  let key = d.key.flatMap(SortKey.init(rawValue:)) else { return }
            var spec = parent.pane.sort
            spec.key = key
            spec.order = d.ascending ? .ascending : .descending
            parent.pane.sort = spec
        }

        func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
            tableColumn?.identifier.rawValue == Column.name.rawValue ? entries[row].name : nil
        }

        // MARK: Drag & drop

        func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            // Entries inside an archive are not files: copy them out with COPY.
            row < entries.count && !parent.pane.isInArchive ? entries[row].url as NSURL : nil
        }

        /// Drops go into the folder under the pointer, else into the pane's directory.
        /// Copy by default; ⌥ moves (as in RO).
        func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                       proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
            guard !parent.pane.isInArchive,
                  let target = dropTarget(row: row, op: op, tableView: tableView) else { return [] }
            let urls = Self.urls(from: info)
            if urls.isEmpty { return [] }
            // Dropping into the folder the items come from, or onto themselves, does nothing.
            let t = target.standardizedFileURL
            if urls.allSatisfy({ $0.deletingLastPathComponent().standardizedFileURL == t || $0.standardizedFileURL == t }) {
                return []
            }
            return NSEvent.modifierFlags.contains(.option) ? .move : .copy
        }

        func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                       dropOperation op: NSTableView.DropOperation) -> Bool {
            guard let target = dropTarget(row: row, op: op, tableView: tableView) else { return false }
            let urls = Self.urls(from: info)
            guard !urls.isEmpty else { return false }
            parent.model.activate(parent.pane.side)
            parent.model.transfer(urls, to: target, move: NSEvent.modifierFlags.contains(.option))
            return true
        }

        private func dropTarget(row: Int, op: NSTableView.DropOperation, tableView: NSTableView) -> URL? {
            if op == .on, row >= 0, row < entries.count, entries[row].isFolder { return entries[row].url }
            tableView.setDropRow(-1, dropOperation: .on)
            return parent.pane.url
        }

        static func urls(from info: NSDraggingInfo) -> [URL] {
            (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                 options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        }

        @objc func doubleClicked(_ sender: NSTableView) {
            let row = sender.clickedRow
            guard row >= 0, row < entries.count else { return }
            parent.model.activate(parent.pane.side)
            parent.model.open(parent.pane.side, entries[row],
                              enterPackages: NSEvent.modifierFlags.contains(.option))
        }
    }
}

/// The table itself: reports focus and hands keys to the model first.
final class ROTableView: NSTableView {
    var side: Side = .left
    weak var model: AppModel?

    override func layout() {
        super.layout()
        fitNameColumn()
    }

    /// Shrinks the name column when the others (e.g. wider in a wider font)
    /// would push the table past the pane, so nothing scrolls sideways.
    func fitNameColumn() {
        guard let clip = enclosingScrollView?.contentView, clip.bounds.width > 0,
              let name = tableColumns.first(where: { $0.identifier.rawValue == Column.name.rawValue }) else { return }
        let total = tableColumns.reduce(0) { $0 + $1.width + intercellSpacing.width }
        let overflow = total - clip.bounds.width
        guard overflow > 0.5, name.width > name.minWidth else { return }
        name.width = max(name.minWidth, name.width - overflow)
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { model?.activate(side) }
        return ok
    }

    override func keyDown(with event: NSEvent) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["RO_KEYLOG"] != nil {
            FileHandle.standardError.write(Data("keyDown \(event.keyCode) side=\(side)\n".utf8))
        }
        #endif
        if model?.handleKey(event, side: side) == true { return }
        super.keyDown(with: event)
    }

    // Quick Look panel control through the responder chain.
    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { panel.dataSource = QuickLook.shared }
    }
    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {}

    override func mouseDown(with event: NSEvent) {
        model?.activate(side)
        super.mouseDown(with: event)
    }
}

/// Row with a theme-defined selection colour (retro theme).
final class ThemedRowView: NSTableRowView {
    var selectionColor: NSColor = .selectedContentBackgroundColor

    override func drawSelection(in dirtyRect: NSRect) {
        selectionColor.setFill()
        bounds.fill()
    }

    override var interiorBackgroundStyle: NSView.BackgroundStyle { isSelected ? .emphasized : .normal }
}

final class FileCell: NSTableCellView {
    private var iconWidth: NSLayoutConstraint?
    private var iconGap: NSLayoutConstraint?
    private var normalColor: NSColor?
    private var selectedColor: NSColor?

    /// The text colour, and the one on a selected row (nil = the same).
    func setTextColor(_ color: NSColor, selected: NSColor?) {
        normalColor = color
        selectedColor = selected
        updateTextColor()
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { updateTextColor() }
    }

    private func updateTextColor() {
        guard let normalColor else { return }
        textField?.textColor = backgroundStyle == .emphasized ? (selectedColor ?? normalColor) : normalColor
    }

    /// Without an icon the name starts at the left edge.
    func showIcon(_ show: Bool) {
        imageView?.isHidden = !show
        iconWidth?.constant = show ? 16 : 0
        iconGap?.constant = show ? 5 : 0
    }
    init(identifier: NSUserInterfaceItemIdentifier, withIcon: Bool) {
        super.init(frame: .zero)
        self.identifier = identifier
        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingMiddle
        text.translatesAutoresizingMaskIntoConstraints = false
        addSubview(text)
        textField = text
        if withIcon {
            let image = NSImageView()
            image.translatesAutoresizingMaskIntoConstraints = false
            addSubview(image)
            imageView = image
            let iconWidth = image.widthAnchor.constraint(equalToConstant: 16)
            let iconGap = text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 5)
            self.iconWidth = iconWidth
            self.iconGap = iconGap
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
                image.centerYAnchor.constraint(equalTo: centerYAnchor),
                iconWidth,
                image.heightAnchor.constraint(equalToConstant: 16),
                iconGap,
            ])
        } else {
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2).isActive = true
        }
        NSLayoutConstraint.activate([
            text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

extension Column {
    var title: String {
        switch self {
        case .name: String(localized: "Name")
        case .size: String(localized: "Size")
        case .date: String(localized: "Date")
        case .time: String(localized: "Time")
        case .tags: String(localized: "Tags")
        case .kind: String(localized: "Kind")
        }
    }

    var sortKey: SortKey? {
        switch self {
        case .name: .name
        case .size: .size
        case .date, .time: .date
        case .kind: .type
        case .tags: nil
        }
    }
}

private extension NSFont {
    convenience init(_ base: NSFont, bold: Bool) {
        let d = bold ? base.fontDescriptor.withSymbolicTraits(.bold) : base.fontDescriptor
        self.init(descriptor: d, size: base.pointSize)!
    }
}

/// Cached Finder icons.
@MainActor
enum Icons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for e: Entry) -> NSImage {
        // Folders and plain files share icons by type; apps, packages and links get their own.
        let key: String
        if e.isPackage || e.isSymlink { key = e.url.path }
        else if e.isFolder { key = "/folder" }
        else { key = "." + e.fileExtension }
        if let img = cache[key] { return img }
        let img: NSImage
        if e.isPackage || e.isSymlink { img = NSWorkspace.shared.icon(forFile: e.url.path) }
        else if e.isFolder { img = NSWorkspace.shared.icon(for: .folder) }
        else { img = NSWorkspace.shared.icon(for: UTType(filenameExtension: e.fileExtension) ?? .data) }
        cache[key] = img
        return img
    }
}
