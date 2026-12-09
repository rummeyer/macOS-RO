import Foundation

/// RO's `&` flags in a command.
public struct CommandFlags: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// `&b` – do not stop on a failing command.
    public static let noBreak = CommandFlags(rawValue: 1 << 0)
    /// `&c` – run in the source directory.
    public static let cdSource = CommandFlags(rawValue: 1 << 1)
    /// `&C` – run in the target directory.
    public static let cdTarget = CommandFlags(rawValue: 1 << 2)
    /// `&d` – keep the selection.
    public static let keepSelection = CommandFlags(rawValue: 1 << 3)
    /// `&r` – reload the source pane afterwards.
    public static let reloadSource = CommandFlags(rawValue: 1 << 4)
    /// `&R` – reload the target pane afterwards.
    public static let reloadTarget = CommandFlags(rawValue: 1 << 5)
    /// `&w` – show the output window and keep it open.
    public static let waitOutput = CommandFlags(rawValue: 1 << 6)
}

/// Where a command runs: the source (active) and target pane.
public struct CommandContext: Sendable {
    public var source: URL?
    public var target: URL?
    public var sourceVolume: URL?
    public var targetVolume: URL?

    public init(source: URL?, target: URL?, sourceVolume: URL? = nil, targetVolume: URL? = nil) {
        self.source = source
        self.target = target
        self.sourceVolume = sourceVolume ?? source.flatMap { VolumeInfo.of($0)?.url }
        self.targetVolume = targetVolume ?? target.flatMap { VolumeInfo.of($0)?.url }
    }
}

/// A parsed command string with RO's `%` placeholders and `&` flags.
///
/// Quoted placeholders (`%f %n %p %t %s %d`) are shell-quoted with single
/// quotes, so any file name is safe; the upper-case ones insert the text
/// raw. `%r`/`%R` insert what the user typed, raw (it is meant to be shell
/// text). A command with a per-file placeholder (`%f %F %n %N %r`) runs once
/// per selected entry, otherwise once.
public struct CommandTemplate: Sendable, Equatable {
    enum Part: Sendable, Equatable {
        case text(String)
        case placeholder(Character)
    }

    let parts: [Part]
    public let flags: CommandFlags

    public init(_ command: String) {
        var parts: [Part] = []
        var flags: CommandFlags = []
        var text = ""
        let chars = Array(command)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if (c == "%" || c == "&"), i + 1 < chars.count {
                let n = chars[i + 1]
                if n == c { text.append(c); i += 2; continue }
                if c == "%", "fFnNpPtTsSdDrRa".contains(n) {
                    if !text.isEmpty { parts.append(.text(text)); text = "" }
                    parts.append(.placeholder(n))
                    i += 2
                    continue
                }
                if c == "&", let flag = Self.flag(n) {
                    flags.insert(flag)
                    i += 2
                    continue
                }
            }
            text.append(c)
            i += 1
        }
        if !text.isEmpty { parts.append(.text(text)) }
        // Flags are written at the end ("… %f &c &r"): drop the spaces they leave.
        if case .text(let last)? = parts.last {
            let trimmed = String(last.reversed().drop { $0 == " " }.reversed())
            parts[parts.count - 1] = .text(trimmed)
            if trimmed.isEmpty { parts.removeLast() }
        }
        self.parts = parts
        self.flags = flags
    }

    static func flag(_ c: Character) -> CommandFlags? {
        switch c {
        case "b": .noBreak
        case "c": .cdSource
        case "C": .cdTarget
        case "d": .keepSelection
        case "r": .reloadSource
        case "R": .reloadTarget
        case "w": .waitOutput
        default: nil
        }
    }

    private func uses(_ set: String) -> Bool {
        parts.contains { if case .placeholder(let c) = $0 { return set.contains(c) } else { return false } }
    }

    /// Runs once per selected entry.
    public var isPerFile: Bool { uses("fFnNr") }
    /// Needs a string from the user for every file (`%r`).
    public var asksPerFile: Bool { uses("r") }
    /// Needs a string from the user once (`%R`).
    public var asksOnce: Bool { uses("R") }

    /// The working directory for the command (`&c`, `&C`), else the source directory.
    public func workingDirectory(_ ctx: CommandContext) -> URL? {
        if flags.contains(.cdTarget) { return ctx.target }
        return ctx.source
    }

    /// The shell text for one run.
    public func expand(_ ctx: CommandContext, file: URL? = nil, perFile: String? = nil, once: String? = nil) -> String {
        var out = ""
        for part in parts {
            switch part {
            case .text(let t): out += t
            case .placeholder(let p):
                switch p {
                case "f": out += Self.quote(file?.path ?? "")
                case "F": out += file?.path ?? ""
                case "n": out += Self.quote(file?.lastPathComponent ?? "")
                case "N": out += file?.lastPathComponent ?? ""
                case "p": out += Self.quote(ctx.source?.path ?? "")
                case "P": out += ctx.source?.path ?? ""
                case "t": out += Self.quote(ctx.target?.path ?? "")
                case "T": out += ctx.target?.path ?? ""
                case "s": out += Self.quote(ctx.sourceVolume?.path ?? "")
                case "S": out += ctx.sourceVolume?.path ?? ""
                case "d": out += Self.quote(ctx.targetVolume?.path ?? "")
                case "D": out += ctx.targetVolume?.path ?? ""
                case "r": out += perFile ?? ""
                case "R": out += once ?? ""
                case "a": out += "RO"
                default: break
                }
            }
        }
        return out
    }

    /// Single-quotes a string for zsh: `it's` → `'it'\''s'`.
    public static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
