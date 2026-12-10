import SwiftUI
import ROCore

/// Glue between ROCore and the views: owns the workspace and the config, starts operations.
@MainActor @Observable
final class AppModel {
    let workspace = Workspace()
    private(set) var config = ROConfig.defaults
    let configURL: URL
    /// Index of the visible button bank.
    var bank = 0
    /// Queued requesters; the first is shown.
    var prompts: [Prompt] = []
    /// Running file operations (one at a time; the chain orders them).
    var operations: [RunningOperation] = []
    let updater = Updater()
    @ObservationIgnored var operationChain: Task<Void, Never>?
    let output = OutputLog()
    /// LFOLD: the hidden pane, if any.
    var folded: Side?
    /// Bumped when volumes are mounted or unmounted.
    var volumesVersion = 0
    @ObservationIgnored var lastPattern = "*"
    /// The global hot keys registered last.
    @ObservationIgnored private var registeredHotKeys: [HotKey]?
    @ObservationIgnored var startup: Task<Void, Never>?
    @ObservationIgnored private var volumeObservers: [NSObjectProtocol] = []
    /// Set by the main view, so the model can open the output window.
    @ObservationIgnored var openWindowAction: OpenWindowAction?
    /// The lists, so keyboard focus can be moved to the active one.
    @ObservationIgnored private var tables: [Side: WeakTable] = [:]
    /// Finder, Terminal, Quick Look, quitting – replaced in tests.
    @ObservationIgnored let system: SystemActions
    /// Moves an item to the Trash; nil = the real Trash. Replaced in tests.
    @ObservationIgnored let trash: (@Sendable (URL) throws -> Void)?

    /// - Parameters:
    ///   - configURL: the config file; default `RO_CONFIG` or Application Support.
    ///   - loadStartDirectories: load the configured directories at start.
    init(configURL: URL? = nil, loadStartDirectories: Bool = true, system: SystemActions = .live,
         trash: (@Sendable (URL) throws -> Void)? = nil) {
        self.configURL = configURL
            ?? ProcessInfo.processInfo.environment["RO_CONFIG"].map { URL(fileURLWithPath: $0) }
            ?? ConfigStore.defaultURL
        self.system = system
        self.trash = trash
        L10n.language = L10n.appLanguage
        updater.model = self
        loadConfig(initial: true)
        if loadStartDirectories { startup = Task { await self.loadStartDirectories() } }
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            volumeObservers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.volumesVersion += 1 }
            })
        }
    }

    var active: Pane { workspace.active }
    var theme: Theme { config.general.theme == .retro ? .retro(pixelFont: config.general.pixelFont) : .modern }

    func register(_ table: ROTableView, for side: Side) { tables[side] = WeakTable(table: table) }

    /// The window with the listviews.
    var mainWindow: NSWindow? { Side.allCases.lazy.compactMap { self.tables[$0]?.table?.window }.first }

    /// Moves keyboard focus to the active pane's list.
    func focusActivePane() {
        let side = workspace.activeSide
        DispatchQueue.main.async { [weak self] in
            guard let table = self?.tables[side]?.table, let window = table.window else { return }
            if window.firstResponder !== table { window.makeFirstResponder(table) }
        }
    }

    func activate(_ side: Side) {
        workspace.activeSide = side
    }

    // MARK: Config

    func loadConfig(initial: Bool = false) {
        installSchema()
        do {
            let new = try ConfigStore.loadOrCreate(at: configURL)
            if !initial { workspace.status = String(ro: "Config reloaded") }
            apply(new)
            applyLanguage()
        } catch {
            // Keep the last good config.
            workspace.status = String(ro: "Config error: \(error.message)")
            if initial { apply(.defaults) }
        }
    }

    /// Settings window "Use": apply without saving.
    func useConfig(_ new: ROConfig) {
        workspace.status = String(ro: "Settings in use (not saved)")
        apply(new)
        reloadBoth()
    }

    /// Settings window "Save": write config.json and apply. False if it could not be written.
    @discardableResult
    func saveConfig(_ new: ROConfig) -> Bool {
        do {
            let language = config.general.language
            try ConfigStore.save(new, to: configURL)
            workspace.status = new.general.language == language
                ? String(ro: "Settings saved") : String(ro: "Settings saved – the language changes when RO is restarted")
            apply(new)
            applyLanguage()
            reloadBoth()
            return true
        } catch {
            workspace.status = String(ro: "Cannot save settings: \(Format.error(error))")
            return false
        }
    }

    /// The saved language for the next start: macOS picks the app's language once, as it
    /// launches, by the `AppleLanguages` default. Not while hosting tests: that is the real
    /// app's defaults.
    private func applyLanguage() {
        guard !Self.isRunningTests else { return }
        if let languages = config.general.language.appleLanguages {
            UserDefaults.standard.set(languages, forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
    }

    /// Puts the JSON Schema next to the config, so editors validate and complete it.
    private func installSchema() {
        guard let src = Bundle.main.url(forResource: "config.schema", withExtension: "json") else { return }
        let dst = configURL.deletingLastPathComponent().appendingPathComponent("config.schema.json")
        guard let data = try? Data(contentsOf: src), (try? Data(contentsOf: dst)) != data else { return }
        try? FileManager.default.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: dst, options: .atomic)
    }

    /// Sets `new` as the config; a global hot key that cannot be registered
    /// replaces the status message.
    private func apply(_ new: ROConfig) {
        config = new
        registerGlobalHotKeys()
        for side in Side.allCases {
            let pane = workspace.pane(side)
            pane.apply(new.panes[side], showHidden: new.general.showHidden, historyLimit: new.general.history)
            pane.autoRefresh = true
        }
        if bank >= banks.count { bank = 0 }
    }

    /// Registers the global hot keys when they changed.
    private func registerGlobalHotKeys() {
        let globals = config.hotKeys.filter(\.global)
        guard globals != registeredHotKeys else { return }
        registeredHotKeys = globals
        let failed = system.registerHotKeys(globals) { [weak self] in self?.run($0) }
        if !failed.isEmpty {
            workspace.status = String(ro: "Global hot key \(failed.joined(separator: ", ")) could not be registered")
        }
    }

    /// FRONT: RO and its main window to the front – opened again if it was closed.
    func front() {
        system.activate()
        if let window = mainWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            focusActivePane()
        } else {
            openWindowAction?(id: "main")
        }
    }

    private func loadStartDirectories() async {
        let home = FileManager.default.homeDirectoryForCurrentUser
        for side in Side.allCases {
            let settings = config.panes[side]
            let pane = workspace.pane(side)
            let buffers = config.buffers.compactMap { expand($0) }
            pane.setHistory(buffers)
            let url = expand(settings.load) ?? home
            await workspace.perform { try await pane.load(url) }
            if pane.url == nil { await load(side, home) }
            pane.page = settings.page
        }
        focusActivePane()
    }

    /// Expands `~` in a config path; nil for empty strings.
    func expand(_ path: String) -> URL? {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return PathResolver.expand(trimmed, relativeTo: nil)
    }

    func openConfigFile() {
        system.open(configURL)
    }

    func revealConfigFile() {
        system.reveal([configURL])
    }

    // MARK: Banks

    var banks: [[ButtonConfig?]] { config.banks.isEmpty ? [[]] : config.banks }

    func nextBank() { bank = (bank + 1) % banks.count }
    func previousBank() { bank = (bank - 1 + banks.count) % banks.count }

    // MARK: Navigation

    func load(_ side: Side, _ url: URL) async {
        let pane = workspace.pane(side)
        await workspace.perform { try await pane.load(url) }
    }

    func parent(_ side: Side) {
        let pane = workspace.pane(side)
        Task { await workspace.perform { try await pane.parent() } }
    }

    func root(_ side: Side) {
        let pane = workspace.pane(side)
        Task { await workspace.perform { try await pane.root() } }
    }

    func reload(_ side: Side) {
        let pane = workspace.pane(side)
        Task { await workspace.perform { try await pane.reload() } }
    }

    func reloadBoth() {
        reload(.left)
        reload(.right)
    }

    func go(_ side: Side, to url: URL) {
        Task { await load(side, url) }
    }

    /// Path field input: returns false if the path does not resolve.
    @discardableResult
    func enterPath(_ side: Side, _ text: String) -> Bool {
        let pane = workspace.pane(side)
        guard let url = PathResolver.resolve(text, relativeTo: pane.url) else {
            workspace.status = String(ro: "Directory not found: \(text)")
            return false
        }
        go(side, to: url)
        return true
    }

    /// Drive button: loads into the pane below it, or the active one in "active" mode.
    func drive(_ drive: Drive, under side: Side) {
        let target = config.general.driveButtons == .active ? workspace.activeSide : side
        guard let url = PathResolver.resolve(drive.path, relativeTo: nil) else {
            workspace.status = String(ro: "Directory not found: \(drive.path)")
            return
        }
        activate(target)
        go(target, to: url)
    }

    /// Double-click / Return on an entry: enter folders and archives (general.enterArchives;
    /// with ⌥ always), run the filetype action on files.
    func open(_ side: Side, _ entry: Entry, enterPackages: Bool = false) {
        let pane = workspace.pane(side)
        if entry.isFolder || (enterPackages && entry.isDirectory) {
            go(side, to: entry.url)
        } else if !pane.isInArchive, config.general.enterArchives || enterPackages, ArchiveReader.isBrowsable(entry.url) {
            go(side, to: entry.url)
        } else {
            activate(side)
            action([entry])
        }
    }

    func toggleHidden() {
        let value = !workspace.left.showHidden
        workspace.left.showHidden = value
        workspace.right.showHidden = value
        reloadBoth()
    }

    func switchActive() {
        workspace.toggleActive()
        focusActivePane()
    }

    // MARK: Keys

    /// Keys pressed while a list has focus. Returns true if handled.
    func handleKey(_ event: NSEvent, side: Side) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let pane = workspace.pane(side)
        switch event.keyCode {
        case KeyCode.returnKey, KeyCode.enter:
            guard mods.isEmpty || mods == .option, pane.page == .directory,
                  let entry = pane.selectedEntries.first else { return false }
            open(side, entry, enterPackages: mods == .option)
            return true
        case KeyCode.delete where mods == .command || mods == [.command, .option]:
            guard pane.page == .directory else { return false }
            deleteSelection(permanently: mods.contains(.option))
            return true
        case KeyCode.delete where mods.isEmpty:
            guard pane.page == .directory else { return false }
            parent(side)
            return true
        case KeyCode.tab where mods == .option:
            nextBank()
            return true
        case KeyCode.tab where mods == [.option, .shift]:
            previousBank()
            return true
        case KeyCode.tab where mods.isEmpty || mods == .shift,
             KeyCode.grave where mods.isEmpty,
             KeyCode.isoSection where mods.isEmpty:
            switchActive()
            return true
        case KeyCode.space where mods.isEmpty:
            runFunction(.quicklook)
            return true
        default:
            break
        }
        // RO's underscore shortcuts: the letter alone triggers the button.
        guard mods.isEmpty || mods == .shift,
              let ch = event.charactersIgnoringModifiers?.lowercased().first,
              ch.isLetter || ch.isNumber else { return false }
        for case let button? in banks[bank] where button.parsedLabel.hotkey == ch {
            run(button.action)
            return true
        }
        return false
    }
}

enum KeyCode {
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let tab: UInt16 = 48
    static let delete: UInt16 = 51
    static let grave: UInt16 = 50      // ` on ANSI keyboards
    static let isoSection: UInt16 = 10 // ^ on German (ISO) keyboards, above Tab
    static let space: UInt16 = 49
}

struct WeakTable {
    weak var table: ROTableView?
}

extension AppModel {
    /// True while the app hosts unit tests.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestSessionIdentifier"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    /// The app's model. While hosting unit tests it uses a throwaway config
    /// and loads no directories, so tests never see the user's settings or files.
    static func forThisProcess() -> AppModel {
        let model: AppModel
        if isRunningTests {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("RO-test-host-\(UUID().uuidString)")
            model = AppModel(configURL: dir.appendingPathComponent("config.json"), loadStartDirectories: false,
                             trash: { _ in throw CocoaError(.featureUnsupported) })
        } else {
            model = AppModel()
        }
        current = model
        return model
    }
}
