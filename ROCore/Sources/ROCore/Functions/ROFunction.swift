/// RO's internal functions (PLAN.md §5), as used in `"function"` fields.
public enum ROFunction: String, CaseIterable, Sendable {
    // Selection
    case all, none, toggle, byname, update, compare, bytes, fit
    // File operations
    case action, copy, copyas, move, moveas, delete, rename, dup, makedir, mdload, touch, setdate
    case tags, protect, info, disk
    // Panes
    case change, parent, lparent, rparent, root, lroot, rroot, reload, lreload, rreload
    case current, lcopy, lswap, lfold, lactive, ractive, directory, buffers, volumes
    // Archives
    case listarc, unarc
    // App
    case help, about, quit
    // New on macOS
    case quicklook, terminal, reveal, front

    /// Old RO names that map to a function here.
    static let aliases: [String: ROFunction] = [
        "note": .tags, "comment": .tags, "refresh": .reload, "pattern": .byname,
        "reverse": .toggle, "view": .quicklook, "finder": .reveal,
    ]

    /// Parses a function name, case-insensitive, accepting RO's aliases.
    public init?(name: String) {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        if let f = ROFunction(rawValue: key) { self = f; return }
        if let f = Self.aliases[key] { self = f; return }
        return nil
    }

    /// RO functions that have no meaning on macOS (PLAN.md §5, "drop").
    public static let dropped: Set<String> = ["expand", "shrink", "assign", "copydev", "icon", "relabel", "reboot"]

    /// Functions that change the active pane's directory or the selected entries;
    /// refused while the pane shows the inside of an archive (read-only).
    public var changesSource: Bool {
        switch self {
        case .move, .moveas, .delete, .rename, .dup, .makedir, .mdload, .touch, .setdate, .tags, .protect: true
        default: false
        }
    }

    /// Upper-case name as in RO's manual.
    public var displayName: String { rawValue.uppercased() }
}
