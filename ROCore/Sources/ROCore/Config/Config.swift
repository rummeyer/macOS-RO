import Foundation

// The content of RO.prefs as JSON (PLAN.md §4).
//
// Every field is optional when decoding: a missing field takes its default,
// unknown keys are ignored, so older and hand-written configs keep loading.

public struct ROConfig: Codable, Hashable, Sendable {
    public var schema: String?
    public var version: Int
    public var general: General
    public var copy: CopySettings
    public var delete: DeleteSettings
    public var panes: Panes
    public var fileTypes: FileTypes
    public var archiveTypes: [ArchiveType]
    public var drives: [Drive]
    public var hotDirs: [String]
    public var buffers: [String]
    public var menu: [MenuItem]
    public var hotKeys: [HotKey]
    public var banks: [[ButtonConfig?]]

    public init(schema: String? = nil, version: Int = 1, general: General = .init(), copy: CopySettings = .init(),
                delete: DeleteSettings = .init(), panes: Panes = .init(), fileTypes: FileTypes = .init(),
                archiveTypes: [ArchiveType] = [], drives: [Drive] = [], hotDirs: [String] = [],
                buffers: [String] = [], menu: [MenuItem] = [], hotKeys: [HotKey] = [],
                banks: [[ButtonConfig?]] = []) {
        self.schema = schema; self.version = version; self.general = general; self.copy = copy
        self.delete = delete; self.panes = panes; self.fileTypes = fileTypes; self.archiveTypes = archiveTypes
        self.drives = drives; self.hotDirs = hotDirs; self.buffers = buffers; self.menu = menu
        self.hotKeys = hotKeys; self.banks = banks
    }

    enum CodingKeys: String, CodingKey {
        case schema = "$schema"
        case version, general, copy, delete, panes, fileTypes, archiveTypes, drives, hotDirs, buffers, menu, hotKeys, banks
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Missing sections take the built-in defaults (buttons, drives, …).
        let d = ROConfig.defaults
        schema = try c.decodeIfPresent(String.self, forKey: .schema) ?? d.schema
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? d.version
        general = try c.decodeIfPresent(General.self, forKey: .general) ?? d.general
        copy = try c.decodeIfPresent(CopySettings.self, forKey: .copy) ?? d.copy
        delete = try c.decodeIfPresent(DeleteSettings.self, forKey: .delete) ?? d.delete
        panes = try c.decodeIfPresent(Panes.self, forKey: .panes) ?? d.panes
        fileTypes = try c.decodeIfPresent(FileTypes.self, forKey: .fileTypes) ?? d.fileTypes
        archiveTypes = try c.decodeIfPresent([ArchiveType].self, forKey: .archiveTypes) ?? d.archiveTypes
        drives = try c.decodeIfPresent([Drive].self, forKey: .drives) ?? d.drives
        hotDirs = try c.decodeIfPresent([String].self, forKey: .hotDirs) ?? d.hotDirs
        buffers = try c.decodeIfPresent([String].self, forKey: .buffers) ?? d.buffers
        menu = try c.decodeIfPresent([MenuItem].self, forKey: .menu) ?? d.menu
        hotKeys = try c.decodeIfPresent([HotKey].self, forKey: .hotKeys) ?? d.hotKeys
        banks = try c.decodeIfPresent([[ButtonConfig?]].self, forKey: .banks) ?? d.banks
    }
}

// MARK: - Sections

public enum OutputMode: String, Codable, CaseIterable, Sendable { case off, on, auto }
public enum CompletedMode: String, Codable, CaseIterable, Sendable { case quiet, flash, popup }
public enum DriveButtonMode: String, Codable, CaseIterable, Sendable { case normal, active }
/// The appearance: the Mac look, the classic Amiga look (Workbench 2 pens and
/// the Topaz-style pixel font) or MagicWB (its palette, a readable font).
public enum ThemeName: String, Codable, CaseIterable, Sendable { case modern, retro, magicwb }

/// The app's language: the system's, or English or German whatever the system says.
public enum LanguageName: String, Codable, CaseIterable, Sendable {
    case system, en, de

    /// The value for the `AppleLanguages` default; nil = remove it and follow the system.
    public var appleLanguages: [String]? { self == .system ? nil : [rawValue] }
}
public enum OverwritePolicy: String, Codable, CaseIterable, Sendable { case always, never, older, verify }

public struct ClockSettings: Codable, Hashable, Sendable {
    public var day = true
    public var date = true
    public var time = true
    public var seconds = false
    /// Free memory after the clock, like RO's SHOWMEMORY.
    public var memory = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ClockSettings()
        day = try c.decodeIfPresent(Bool.self, forKey: .day) ?? d.day
        date = try c.decodeIfPresent(Bool.self, forKey: .date) ?? d.date
        time = try c.decodeIfPresent(Bool.self, forKey: .time) ?? d.time
        seconds = try c.decodeIfPresent(Bool.self, forKey: .seconds) ?? d.seconds
        memory = try c.decodeIfPresent(Bool.self, forKey: .memory) ?? d.memory
    }
}

public struct General: Codable, Hashable, Sendable {
    public var quitVerify = true
    public var history = 50
    public var showHidden = false
    /// Return and double-click on an archive (zip, tar, 7z, …) show its contents
    /// like a directory; false = they run its filetype action (⌥ still enters).
    public var enterArchives = true
    public var output: OutputMode = .auto
    public var completed: CompletedMode = .flash
    public var driveButtons: DriveButtonMode = .normal
    /// Drive buttons show an icon before their label (as in MorphOS RO).
    public var driveIcons = false
    public var hotDirs: DriveButtonMode = .active
    public var theme: ThemeName = .modern
    public var language: LanguageName = .system
    public var terminal = "Terminal"
    public var clock = ClockSettings()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = General()
        quitVerify = try c.decodeIfPresent(Bool.self, forKey: .quitVerify) ?? d.quitVerify
        history = try c.decodeIfPresent(Int.self, forKey: .history) ?? d.history
        showHidden = try c.decodeIfPresent(Bool.self, forKey: .showHidden) ?? d.showHidden
        enterArchives = try c.decodeIfPresent(Bool.self, forKey: .enterArchives) ?? d.enterArchives
        output = try c.decodeIfPresent(OutputMode.self, forKey: .output) ?? d.output
        completed = try c.decodeIfPresent(CompletedMode.self, forKey: .completed) ?? d.completed
        driveButtons = try c.decodeIfPresent(DriveButtonMode.self, forKey: .driveButtons) ?? d.driveButtons
        driveIcons = try c.decodeIfPresent(Bool.self, forKey: .driveIcons) ?? d.driveIcons
        hotDirs = try c.decodeIfPresent(DriveButtonMode.self, forKey: .hotDirs) ?? d.hotDirs
        theme = try c.decodeIfPresent(ThemeName.self, forKey: .theme) ?? d.theme
        // 1.2.0 had a pixel font switch; retro without it is now MagicWB.
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        if theme == .retro, try legacy.decodeIfPresent(Bool.self, forKey: .pixelFont) == false { theme = .magicwb }
        language = try c.decodeIfPresent(LanguageName.self, forKey: .language) ?? d.language
        terminal = try c.decodeIfPresent(String.self, forKey: .terminal) ?? d.terminal
        clock = try c.decodeIfPresent(ClockSettings.self, forKey: .clock) ?? d.clock
    }
}

private enum LegacyKeys: String, CodingKey { case pixelFont }

public struct CopySettings: Codable, Hashable, Sendable {
    public var keepDates = true
    public var keepAttributes = true
    public var verify = false
    public var checkFit = true
    public var overwrite: OverwritePolicy = .verify

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CopySettings()
        keepDates = try c.decodeIfPresent(Bool.self, forKey: .keepDates) ?? d.keepDates
        keepAttributes = try c.decodeIfPresent(Bool.self, forKey: .keepAttributes) ?? d.keepAttributes
        verify = try c.decodeIfPresent(Bool.self, forKey: .verify) ?? d.verify
        checkFit = try c.decodeIfPresent(Bool.self, forKey: .checkFit) ?? d.checkFit
        overwrite = try c.decodeIfPresent(OverwritePolicy.self, forKey: .overwrite) ?? d.overwrite
    }
}

public struct DeleteSettings: Codable, Hashable, Sendable {
    public var toTrash = true
    public var verify = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = DeleteSettings()
        toTrash = try c.decodeIfPresent(Bool.self, forKey: .toTrash) ?? d.toTrash
        verify = try c.decodeIfPresent(Bool.self, forKey: .verify) ?? d.verify
    }
}

/// Columns of the directory listing (RO's FORMATLEFT/FORMATRIGHT).
public enum Column: String, Codable, CaseIterable, Sendable {
    case name, size, date, time, tags, kind
}

public struct PaneSettings: Codable, Hashable, Sendable {
    public var load = ""
    public var page: PanePage = .directory
    public var first: FirstGroup = .dirs
    public var sort: SortKey = .name
    public var order: SortDirection = .ascending
    public var columns: [Column] = [.name, .size, .date, .time, .tags]

    public init(load: String = "") { self.load = load }

    public var sortSpec: SortSpec { SortSpec(key: sort, order: order, first: first) }

    public init(from decoder: Decoder) throws {
        try self.init(from: decoder, defaults: PaneSettings())
    }

    /// Decodes with side-specific defaults for missing fields.
    init(from decoder: Decoder, defaults d: PaneSettings) throws {
        self = d
        let c = try decoder.container(keyedBy: CodingKeys.self)
        load = try c.decodeIfPresent(String.self, forKey: .load) ?? d.load
        page = try c.decodeIfPresent(PanePage.self, forKey: .page) ?? d.page
        first = try c.decodeIfPresent(FirstGroup.self, forKey: .first) ?? d.first
        sort = try c.decodeIfPresent(SortKey.self, forKey: .sort) ?? d.sort
        order = try c.decodeIfPresent(SortDirection.self, forKey: .order) ?? d.order
        // Unknown column names are skipped instead of failing the whole config.
        if let names = try c.decodeIfPresent([String].self, forKey: .columns) {
            let cols = names.compactMap { Column(rawValue: $0.lowercased()) }
            columns = cols.contains(.name) ? cols : [.name] + cols
        }
    }
}

public struct Panes: Codable, Hashable, Sendable {
    public var left = PaneSettings(load: "~")
    public var right = PaneSettings(load: "~/Downloads")

    public init() {}

    public subscript(side: Side) -> PaneSettings {
        get { side == .left ? left : right }
        set { if side == .left { left = newValue } else { right = newValue } }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Panes()
        left = c.contains(.left) ? try PaneSettings(from: c.superDecoder(forKey: .left), defaults: d.left) : d.left
        right = c.contains(.right) ? try PaneSettings(from: c.superDecoder(forKey: .right), defaults: d.right) : d.right
    }
}

/// RO's FILETYPE (text/binary/default) and CUSTOMTYPE entries.
public struct FileTypes: Codable, Hashable, Sendable {
    public var text = "open -t %f"
    public var binary = "open %f"
    public var `default` = "open %f"
    public var custom: [CustomType] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ROConfig.defaults.fileTypes
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? d.text
        binary = try c.decodeIfPresent(String.self, forKey: .binary) ?? d.binary
        `default` = try c.decodeIfPresent(String.self, forKey: .default) ?? d.default
        custom = try c.decodeIfPresent([CustomType].self, forKey: .custom) ?? d.custom
    }
}

public struct CustomType: Codable, Hashable, Sendable {
    public var pattern: String
    public var magic: String
    public var name: String
    public var action: String

    public init(pattern: String = "*", magic: String = "", name: String = "", action: String = "") {
        self.pattern = pattern; self.magic = magic; self.name = name; self.action = action
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pattern = try c.decodeIfPresent(String.self, forKey: .pattern) ?? "*"
        magic = try c.decodeIfPresent(String.self, forKey: .magic) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        action = try c.decodeIfPresent(String.self, forKey: .action) ?? ""
    }
}

public struct ArchiveType: Codable, Hashable, Sendable {
    public var pattern: String
    public var magic: String
    public var name: String
    public var list: String
    public var extract: String

    public init(pattern: String, magic: String = "", name: String, list: String, extract: String) {
        self.pattern = pattern; self.magic = magic; self.name = name; self.list = list; self.extract = extract
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pattern = try c.decodeIfPresent(String.self, forKey: .pattern) ?? "*"
        magic = try c.decodeIfPresent(String.self, forKey: .magic) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        list = try c.decodeIfPresent(String.self, forKey: .list) ?? ""
        extract = try c.decodeIfPresent(String.self, forKey: .extract) ?? ""
    }
}

public struct Drive: Codable, Hashable, Sendable {
    public var label: String
    public var path: String
    public init(label: String, path: String) { self.label = label; self.path = path }
}

/// What a button, menu item or hotkey does: an internal function or a shell command.
public enum ButtonAction: Hashable, Sendable {
    case function(String)
    case command(String)
    case none
}

public struct ButtonConfig: Codable, Hashable, Sendable {
    public var label: String
    public var function: String?
    public var command: String?

    public init(label: String, function: String? = nil, command: String? = nil) {
        self.label = label; self.function = function; self.command = command
    }

    public static func fn(_ label: String, _ name: String) -> ButtonConfig { .init(label: label, function: name) }
    public static func cmd(_ label: String, _ command: String) -> ButtonConfig { .init(label: label, command: command) }

    public var action: ButtonAction {
        if let function, !function.isEmpty { return .function(function) }
        if let command, !command.isEmpty { return .command(command) }
        return .none
    }

    public var parsedLabel: ButtonLabel { ButtonLabel(label) }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        function = try c.decodeIfPresent(String.self, forKey: .function)
        command = try c.decodeIfPresent(String.self, forKey: .command)
    }
}

public struct MenuItem: Codable, Hashable, Sendable {
    public var label: String
    public var function: String?
    public var command: String?

    public init(label: String, function: String? = nil, command: String? = nil) {
        self.label = label; self.function = function; self.command = command
    }

    public var action: ButtonAction { ButtonConfig(label: label, function: function, command: command).action }
}

public struct HotKey: Codable, Hashable, Sendable {
    public var key: String
    public var function: String?
    public var command: String?
    /// Works in every app, not only while RO is active (RO's commodity hotkeys).
    public var global: Bool

    public init(key: String, function: String? = nil, command: String? = nil, global: Bool = false) {
        self.key = key; self.function = function; self.command = command; self.global = global
    }

    enum CodingKeys: String, CodingKey { case key, function, command, global }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        function = try c.decodeIfPresent(String.self, forKey: .function)
        command = try c.decodeIfPresent(String.self, forKey: .command)
        global = try c.decodeIfPresent(Bool.self, forKey: .global) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(key, forKey: .key)
        try c.encodeIfPresent(function, forKey: .function)
        try c.encodeIfPresent(command, forKey: .command)
        if global { try c.encode(true, forKey: .global) }
    }

    public var action: ButtonAction { ButtonConfig(label: key, function: function, command: command).action }
}
