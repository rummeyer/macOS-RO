/// A button label with RO's underscore shortcut: `"_Copy"` shows "Copy" with
/// the C underlined and is triggered by the `c` key; `"__"` is a literal `_`.
public struct ButtonLabel: Hashable, Sendable {
    public let text: String
    /// Index (in characters of `text`) of the underlined letter.
    public let underlineIndex: Int?

    public init(_ raw: String) {
        var out = ""
        var index: Int?
        var it = Array(raw)
        var i = 0
        while i < it.count {
            if it[i] == "_", i + 1 < it.count {
                if it[i + 1] == "_" { out.append("_"); i += 2; continue }
                if index == nil { index = out.count }
                out.append(it[i + 1])
                i += 2
                continue
            }
            out.append(it[i])
            i += 1
        }
        it = []
        text = out
        underlineIndex = index
    }

    /// The shortcut key, lowercased.
    public var hotkey: Character? {
        guard let underlineIndex else { return nil }
        return Character(Array(text)[underlineIndex].lowercased())
    }

    public var before: String { underlineIndex.map { String(text.prefix($0)) } ?? text }
    public var underlined: String { underlineIndex.map { String(Array(text)[$0]) } ?? "" }
    public var after: String { underlineIndex.map { String(text.dropFirst($0 + 1)) } ?? "" }
}
