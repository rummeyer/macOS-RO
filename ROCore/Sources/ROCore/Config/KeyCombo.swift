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

// MARK: Global hot keys

extension KeyCombo {
    /// Modifier mask for `RegisterEventHotKey` (Carbon's cmdKey, shiftKey, optionKey, controlKey).
    public var carbonModifiers: UInt32 {
        (command ? 0x100 : 0) | (shift ? 0x200 : 0) | (option ? 0x800 : 0) | (control ? 0x1000 : 0)
    }

    /// The virtual key code for a global hot key. Named and function keys have fixed codes;
    /// a character is looked up in `layout` (the current keyboard layout: character → key code),
    /// then in the US layout.
    public func keyCode(layout: [Character: UInt32] = [:]) -> UInt32? {
        if let code = Self.fixedCodes[key] { return code }
        guard key.count == 1, let c = key.first else { return nil }
        return layout[c] ?? Self.usCodes[c]
    }

    static let fixedCodes: [String: UInt32] = [
        "space": 49, "tab": 48, "return": 36, "enter": 76, "escape": 53, "esc": 53, "delete": 51,
        "up": 126, "down": 125, "left": 123, "right": 124,
        "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113,
        "f16": 106, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
    ]

    /// ANSI (US) key positions.
    static let usCodes: [Character: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45,
        "m": 46, ".": 47, "`": 50,
    ]
}

/// A global hot key, ready for `RegisterEventHotKey`.
public struct GlobalHotKey: Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    public var action: ButtonAction
    /// For messages, e.g. ⌃⌥R.
    public var display: String

    public init(keyCode: UInt32, modifiers: UInt32, action: ButtonAction, display: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.action = action; self.display = display
    }

    /// The config's global hot keys (`"global": true`) that can be registered, and the
    /// key texts of those that cannot: an invalid combination, a key without a key code,
    /// or a combination an earlier global hot key already uses (the first one wins).
    /// - Parameter layout: the current keyboard layout, character → key code.
    public static func plan(_ hotKeys: [HotKey], layout: [Character: UInt32] = [:])
        -> (valid: [GlobalHotKey], invalid: [String]) {
        var valid: [GlobalHotKey] = []
        var invalid: [String] = []
        for hk in hotKeys where hk.global {
            guard let combo = KeyCombo(hk.key), let code = combo.keyCode(layout: layout),
                  !valid.contains(where: { $0.keyCode == code && $0.modifiers == combo.carbonModifiers }) else {
                invalid.append(KeyCombo(hk.key)?.display ?? hk.key)
                continue
            }
            valid.append(GlobalHotKey(keyCode: code, modifiers: combo.carbonModifiers, action: hk.action,
                                      display: combo.display))
        }
        return (valid, invalid)
    }
}
