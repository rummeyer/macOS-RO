import Foundation

/// A pane as scripts name it – RO's ARexx `SIDE/A`: `Left`, `Right`, `Active`, `Inactive`.
public enum ScriptSide: String, CaseIterable, Sendable {
    case left, right, active, inactive

    /// Parses a side name, case-insensitive.
    public init(name: String) throws(ScriptError) {
        guard let side = ScriptSide(rawValue: name.trimmingCharacters(in: .whitespaces).lowercased()) else {
            throw .unknownSide(name)
        }
        self = side
    }

    /// The pane this names, given which one is active.
    public func resolve(active: Side) -> Side {
        switch self {
        case .left: .left
        case .right: .right
        case .active: active
        case .inactive: active.other
        }
    }
}

/// Which selected entries a script wants – RO's ARexx `TYPE/A`: `Files`, `Dirs`, `Any`.
public enum ScriptEntryKind: String, CaseIterable, Sendable {
    case any, files, dirs

    public func includes(_ entry: Entry) -> Bool {
        switch self {
        case .any: true
        case .files: !entry.isFolder
        case .dirs: entry.isFolder
        }
    }
}

/// Why a script request cannot be carried out. The message is in RO's language.
public enum ScriptError: Error, Equatable, LocalizedError {
    case unknownSide(String)
    case unknownFunction(String)
    case droppedFunction(String)
    case notFromURL(String)
    case unknownURL(String)
    case missingParameter(String)
    case notADirectory(String)
    case noDirectory
    case notReady
    case commandFailed(String)

    public var message: String {
        switch self {
        case .unknownSide(let s): L10n.text("Unknown pane: %@ (left, right, active or inactive)", s)
        case .unknownFunction(let s): L10n.text("Unknown function: %@", s)
        case .droppedFunction(let s): L10n.text("%@ does not exist on macOS", s.uppercased())
        case .notFromURL(let s): L10n.text("%@ cannot be run from a link", s.uppercased())
        case .unknownURL(let s): L10n.text("Unknown RO link: %@", s)
        case .missingParameter(let s): L10n.text("Missing parameter: %@", s)
        case .notADirectory(let s): L10n.text("Directory not found: %@", s)
        case .noDirectory: L10n.text("No directory loaded")
        case .notReady: L10n.text("RO is not ready yet")
        case .commandFailed(let s): L10n.text("Command failed: %@", s)
        }
    }

    public var errorDescription: String? { message }
}

extension ROFunction {
    /// Parses a function name from a script: like `init?(name:)`, but says why a name fails.
    public static func scripted(_ name: String) throws(ScriptError) -> ROFunction {
        if let f = ROFunction(name: name) { return f }
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        throw dropped.contains(key) ? .droppedFunction(key) : .unknownFunction(name)
    }

    /// Functions a `ro://` link may run: they change no files, run no commands and
    /// don't quit. A link can come from any web page or document, so anything else
    /// needs a shortcut (App Intent) or a button.
    public var allowedFromURL: Bool {
        switch self {
        case .all, .none, .toggle, .byname, .update, .compare, .bytes, .fit, .info, .disk,
             .change, .parent, .lparent, .rparent, .root, .lroot, .rroot, .reload, .lreload, .rreload,
             .current, .lcopy, .lswap, .lfold, .lactive, .ractive, .directory, .buffers, .volumes,
             .help, .about, .quicklook, .reveal, .front:
            true
        case .action, .copy, .copyas, .move, .moveas, .delete, .rename, .dup, .makedir, .mdload,
             .touch, .setdate, .tags, .protect, .listarc, .unarc, .terminal, .quit:
            false
        }
    }
}

/// What a `ro://` link asks for.
///
///     ro://load?side=left&path=~/Downloads
///     ro://select?side=active&pattern=*.jpg
///     ro://function?name=reload
///     ro://activate?side=right
///
/// `side` is optional (default: the active pane). Shell commands can't be run from a link.
public enum ScriptURLRequest: Equatable, Sendable {
    case load(ScriptSide, path: String)
    case select(ScriptSide, pattern: String)
    case function(ROFunction)
    /// SIDE: makes a pane the active one.
    case activate(ScriptSide)

    public static let scheme = "ro"

    public init(_ url: URL) throws(ScriptError) {
        guard url.scheme?.lowercased() == Self.scheme,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw .unknownURL(url.absoluteString)
        }
        // ro://load?… has the action as host; ro:load?… as path.
        let action = (parts.host ?? parts.path).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        var query: [String: String] = [:]
        for item in parts.queryItems ?? [] where query[item.name.lowercased()] == nil {
            query[item.name.lowercased()] = item.value ?? ""
        }
        func required(_ name: String) throws(ScriptError) -> String {
            guard let v = query[name], !v.isEmpty else { throw .missingParameter(name) }
            return v
        }
        let side = try query["side"].map { s throws(ScriptError) in try ScriptSide(name: s) } ?? .active
        switch action {
        case "load":
            self = .load(side, path: try required("path"))
        case "select":
            self = .select(side, pattern: try required("pattern"))
        case "function":
            let f = try ROFunction.scripted(try required("name"))
            guard f.allowedFromURL else { throw .notFromURL(f.rawValue) }
            self = .function(f)
        case "activate":
            self = .activate(try ScriptSide(name: try required("side")))
        default:
            throw .unknownURL(url.absoluteString)
        }
    }
}
