/// A hotkey from the config: `cmd+shift+t`, `ctrl+opt+f5`, `cmd+,`.
public struct KeyCombo: Hashable, Sendable {
    public var key: String
    public var command = false
    public var shift = false
    public var option = false
    public var control = false

    public init?(_ text: String) {
        var parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        // "cmd++" means the plus key.
        if parts.count >= 2, parts.suffix(2) == ["", ""] { parts.removeLast(2); parts.append("+") }
        guard let last = parts.popLast(), !last.isEmpty else { return nil }
        for p in parts {
            switch p {
            case "cmd", "command", "⌘": command = true
            case "shift", "⇧": shift = true
            case "opt", "option", "alt", "⌥": option = true
            case "ctrl", "control", "⌃": control = true
            default: return nil
            }
        }
        let named = ["space", "tab", "return", "enter", "escape", "esc", "delete", "up", "down", "left", "right",
                     "home", "end", "pageup", "pagedown"]
        guard last.count == 1 || named.contains(last) || (last.hasPrefix("f") && Int(last.dropFirst()) != nil) else { return nil }
        key = last
        // A hotkey without a modifier would steal plain typing.
        guard command || option || control else { return nil }
    }

    public var display: String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + key.uppercased()
    }
}
