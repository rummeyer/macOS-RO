import Foundation

/// RENAME with a pattern pair, AmigaDOS style: `IMG_#?.jpg` → `Holiday_#?.jpg`,
/// `*.jpeg` → `*.jpg`.
///
/// The source is a `Pattern` (case-insensitive); each of its wildcards – `#?`
/// (or any `#x`), `?` and `*` – captures what it matched. The target puts the
/// captured parts back in order: its first wildcard (`#?`, `*` or `?`) gets the
/// first capture, and so on. `'` quotes the next character in the target.
public struct RenamePattern: Sendable {
    enum Piece: Equatable { case text(String), wildcard }

    public let source: String
    public let target: String
    private let regex: NSRegularExpression
    private let pieces: [Piece]

    /// Throws `FileOpError` when the source is no valid pattern or the target
    /// has more wildcards than the source.
    public init(source: String, target: String) throws {
        guard let regex = Pattern.capturingRegex(source) else {
            throw FileOpError(L10n.text("Invalid source pattern: %@", source))
        }
        let pieces = Self.parse(target)
        let wanted = pieces.filter { $0 == .wildcard }.count
        if wanted > regex.numberOfCaptureGroups {
            throw FileOpError(L10n.text("The target has more wildcards (%lld) than the source (%lld)",
                                        wanted, regex.numberOfCaptureGroups))
        }
        self.source = source
        self.target = target
        self.regex = regex
        self.pieces = pieces
    }

    /// The new name for `name`, or nil if the source pattern does not match it.
    public func newName(for name: String) -> String? {
        let ns = name as NSString
        guard let m = regex.firstMatch(in: name, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var group = 0
        return pieces.map { piece in
            switch piece {
            case .text(let s): return s
            case .wildcard:
                group += 1
                let r = m.range(at: group)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }.joined()
    }

    static func parse(_ target: String) -> [Piece] {
        var pieces: [Piece] = []
        var text = ""
        let chars = Array(target)
        var i = 0
        func wildcard() {
            if !text.isEmpty { pieces.append(.text(text)); text = "" }
            pieces.append(.wildcard)
        }
        while i < chars.count {
            switch chars[i] {
            case "#" where i + 1 < chars.count && chars[i + 1] == "?": wildcard(); i += 2
            case "*", "?": wildcard(); i += 1
            case "'" where i + 1 < chars.count: text.append(chars[i + 1]); i += 2
            default: text.append(chars[i]); i += 1
            }
        }
        if !text.isEmpty { pieces.append(.text(text)) }
        return pieces
    }
}

/// What renaming a list of names with a pattern would do, with the problems
/// that stop it: invalid names, the same new name twice, a name that is taken.
public struct RenamePreview: Sendable, Equatable {
    public enum Problem: Sendable, Equatable {
        /// Empty, `/`, `.`, `..` or too long.
        case invalid
        /// Two entries would get the same name.
        case duplicate
        /// An entry that is not renamed already has the name.
        case exists

        public var message: String {
            switch self {
            case .invalid: L10n.text("invalid name")
            case .duplicate: L10n.text("name used twice")
            case .exists: L10n.text("already exists")
            }
        }
    }

    public struct Item: Sendable, Equatable {
        public let name: String
        /// nil = the pattern does not match; the entry stays as it is.
        public let newName: String?
        public let problem: Problem?

        /// The entry gets another name (also one differing in case only).
        public var changes: Bool { newName.map { $0 != name } ?? false }
    }

    public let items: [Item]

    /// - Parameters:
    ///   - names: the entries to rename.
    ///   - existing: every name in the directory (including hidden ones).
    public init(names: [String], pattern: RenamePattern, existing: Set<String>) {
        let proposed = names.map { (name: $0, new: pattern.newName(for: $0)) }
        let changing = proposed.filter { $0.new != nil && $0.new != $0.name }
        let freed = Set(changing.map { Self.key($0.name) })
        // Names that stay: what is in the directory, minus what is renamed away.
        let staying = Set(existing.map(Self.key)).union(names.map(Self.key)).subtracting(freed)
        var counts: [String: Int] = [:]
        for c in changing { counts[Self.key(c.new!), default: 0] += 1 }
        items = proposed.map { p in
            guard let new = p.new, new != p.name else { return Item(name: p.name, newName: p.new, problem: nil) }
            let k = Self.key(new)
            let problem: Problem? = !Self.isValidName(new) ? .invalid
                : counts[k, default: 0] > 1 ? .duplicate
                : staying.contains(k) ? .exists : nil
            return Item(name: p.name, newName: new, problem: problem)
        }
    }

    /// The renames to do, in the order of the names.
    public var renames: [(from: String, to: String)] {
        items.filter(\.changes).map { ($0.name, $0.newName!) }
    }

    public var hasProblems: Bool { items.contains { $0.problem != nil } }

    /// Something to rename and nothing in the way.
    public var canRename: Bool { !hasProblems && items.contains(where: \.changes) }

    public static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && name != "." && name != ".." && name.utf8.count <= 255
    }

    /// Names as the Mac's file systems compare them: case- and normalization-insensitive.
    static func key(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }
}

/// The order in which to rename so that no rename hits a name that is still
/// in use: chains (a→b, b→c) run back to front, cycles (a→b, b→a) go through
/// a temporary name.
public enum RenamePlan {
    public struct Step: Sendable, Equatable {
        public let from: String
        public let to: String
        public init(_ from: String, _ to: String) { self.from = from; self.to = to }
    }

    /// - Parameter existing: every name in the directory.
    /// - Throws: `FileOpError` if a new name is used twice or taken by an entry that is not renamed.
    public static func steps(_ renames: [(from: String, to: String)], existing: Set<String>) throws -> [Step] {
        let key = RenamePreview.key
        var pending = renames.filter { $0.from != $0.to }.map { (from: $0.from, to: $0.to) }
        var targets = Set<String>()
        for r in pending where !targets.insert(key(r.to)).inserted {
            throw FileOpError(L10n.text("%@ already exists", r.to))
        }
        var occupied = Set(existing.map(key)).union(pending.map { key($0.from) })
        let sources = Set(pending.map { key($0.from) })
        if let blocked = pending.first(where: { occupied.contains(key($0.to)) && !sources.contains(key($0.to)) }) {
            throw FileOpError(L10n.text("%@ already exists", blocked.to))
        }
        var steps: [Step] = []
        var tempNumber = 0
        while !pending.isEmpty {
            if let i = pending.firstIndex(where: { !occupied.contains(key($0.to)) || key($0.to) == key($0.from) }) {
                let r = pending.remove(at: i)
                steps.append(Step(r.from, r.to))
                occupied.remove(key(r.from))
                occupied.insert(key(r.to))
            } else {
                // Every target is the source of another pending rename: a cycle.
                // Move one source whose name another rename waits for out of the way.
                let waitedFor = Set(pending.map { key($0.to) })
                let i = pending.firstIndex { waitedFor.contains(key($0.from)) } ?? 0
                var temp: String
                repeat {
                    tempNumber += 1
                    temp = ".ro-rename-\(tempNumber)"
                } while occupied.contains(key(temp)) || targets.contains(key(temp))
                steps.append(Step(pending[i].from, temp))
                occupied.remove(key(pending[i].from))
                occupied.insert(key(temp))
                pending[i].from = temp
            }
        }
        return steps
    }
}

extension FileOperations {
    /// Renames entries of `directory` step by step (a `RenamePlan`). If a step
    /// fails, the steps done so far are undone and the error is thrown.
    /// - Returns: the final URLs, one per step that did not go to a temporary name.
    @discardableResult
    public static func rename(_ steps: [RenamePlan.Step], in directory: URL) throws -> [URL] {
        var done: [RenamePlan.Step] = []
        do {
            for s in steps {
                _ = try rename(directory.appendingPathComponent(s.from), to: s.to)
                done.append(s)
            }
        } catch {
            for s in done.reversed() {
                try? FileManager.default.moveItem(at: directory.appendingPathComponent(s.to),
                                                  to: directory.appendingPathComponent(s.from))
            }
            throw error
        }
        // A step whose new name a later step renames again went to a temporary name.
        return steps.enumerated().filter { i, s in !steps[(i + 1)...].contains { $0.from == s.to } }
            .map { directory.appendingPathComponent($0.element.to) }
    }
}
