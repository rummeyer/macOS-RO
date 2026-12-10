import Foundation

/// A file name pattern: shell globs (`*.zip`, `*.{jpg,png}`, `[a-c]*`) and
/// AmigaDOS patterns (`#?.info`, `(a|b)`, `~(#?.bak)`). Case-insensitive,
/// like both file systems.
///
/// Parentheses group only in Amiga style patterns (those using `#`, `|` or a
/// leading `~`); otherwise they match themselves, so `Copy (1).txt` works.
public struct Pattern: Sendable {
    public let source: String
    private let regex: NSRegularExpression?
    private let negated: Bool

    public init(_ source: String) {
        self.source = source
        var body = source
        var neg = false
        if body.hasPrefix("~"), body.count > 1 {
            neg = true
            body.removeFirst()
            // Strip one level of parentheses after ~ — "~(#?.bak)".
            if body.hasPrefix("("), body.hasSuffix(")") { body = String(body.dropFirst().dropLast()) }
        }
        let amiga = neg || body.contains("#") || body.contains("|")
        negated = neg
        regex = try? NSRegularExpression(pattern: "^" + Self.translate(body, amiga: amiga) + "$",
                                         options: [.caseInsensitive, .dotMatchesLineSeparators])
    }

    public func matches(_ name: String) -> Bool {
        guard let regex else { return false }
        let hit = regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
        return hit != negated
    }

    /// A regular expression for a pattern with one capture group per wildcard
    /// (`*`, `?`, `#x`), left to right – for renaming with patterns.
    /// Nil for a negated or broken pattern.
    static func capturingRegex(_ source: String) -> NSRegularExpression? {
        guard !source.isEmpty, !(source.hasPrefix("~") && source.count > 1) else { return nil }
        let amiga = source.contains("#") || source.contains("|")
        return try? NSRegularExpression(pattern: "^(?:" + translate(source, amiga: amiga, capture: true) + ")$",
                                        options: [.caseInsensitive, .dotMatchesLineSeparators])
    }

    /// - Parameter capture: wildcards at this level become capture groups.
    static func translate(_ p: String, amiga: Bool, capture: Bool = false) -> String {
        var out = ""
        let chars = Array(p)
        var i = 0
        var braceDepth = 0
        func atom(at j: Int) -> (String, Int) {
            // One "unit" for Amiga's # operator: a char, a class or a group.
            guard j < chars.count else { return ("", j) }
            if chars[j] == "(" && amiga {
                var depth = 0, k = j
                repeat {
                    if chars[k] == "(" { depth += 1 } else if chars[k] == ")" { depth -= 1 }
                    k += 1
                } while k < chars.count && depth > 0
                return ("(?:" + translate(String(chars[(j + 1)..<(k - 1)]), amiga: true) + ")", k)
            }
            if chars[j] == "[" , let close = chars[(j + 1)...].firstIndex(of: "]") {
                return (charClass(String(chars[(j + 1)..<close])), close + 1)
            }
            if chars[j] == "?" { return (".", j + 1) }
            if chars[j] == "'" && j + 1 < chars.count { return (NSRegularExpression.escapedPattern(for: String(chars[j + 1])), j + 2) }
            return (NSRegularExpression.escapedPattern(for: String(chars[j])), j + 1)
        }
        while i < chars.count {
            let c = chars[i]
            switch c {
            case "*": out += capture ? "(.*)" : ".*"; i += 1
            case "?": out += capture ? "(.)" : "."; i += 1
            case "#" where amiga:
                let (a, next) = atom(at: i + 1)
                out += a.isEmpty ? "\\#" : capture ? "((?:\(a))*)" : "(?:\(a))*"
                i = next
            case "%" where amiga: i += 1 // empty string
            case "'" where amiga && i + 1 < chars.count:
                out += NSRegularExpression.escapedPattern(for: String(chars[i + 1])); i += 2
            case "(" where amiga:
                let (a, next) = atom(at: i)
                out += a
                i = next
            case "|" where amiga: out += "|"; i += 1
            case "[":
                if let close = chars[(i + 1)...].firstIndex(of: "]") {
                    out += charClass(String(chars[(i + 1)..<close]))
                    i = close + 1
                } else { out += "\\["; i += 1 }
            case "{": out += "(?:"; braceDepth += 1; i += 1
            case "}" where braceDepth > 0: out += ")"; braceDepth -= 1; i += 1
            case "," where braceDepth > 0: out += "|"; i += 1
            default:
                out += NSRegularExpression.escapedPattern(for: String(c)); i += 1
            }
        }
        return out
    }

    static func charClass(_ body: String) -> String {
        var b = body
        var neg = false
        if b.hasPrefix("!") || b.hasPrefix("^") || b.hasPrefix("~") { neg = true; b.removeFirst() }
        let escaped = b.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "[", with: "\\[")
        return "[" + (neg ? "^" : "") + escaped + "]"
    }
}
