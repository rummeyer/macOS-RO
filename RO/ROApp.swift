import SwiftUI
import ROCore

@main
struct ROApp: App {
    @State private var model = AppModel.forThisProcess()
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        Window(ROCore.appName, id: "main") {
            MainView()
                .environment(model)
                .environment(\.theme, model.theme)
                .preferredColorScheme(model.theme.colorScheme)
                .onAppear {
                    appDelegate.model = model
                    if !AppModel.isRunningTests { model.updater.launchCheck() }
                    #if DEBUG
                    DebugSnapshot.scheduleIfRequested()
                    #endif
                }
        }
        .defaultSize(width: 1100, height: 760)
        // Retro draws its own title bar; WindowChrome brings the system's back
        // for the modern theme.
        .windowStyle(.hiddenTitleBar)
        .commands { ROCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
        }

        Window("Output", id: "output") {
            OutputWindow()
                .environment(model)
                .environment(\.theme, model.theme)
        }
        .defaultSize(width: 640, height: 320)
        .keyboardShortcut("o", modifiers: [.command, .shift])
        .restorationBehavior(.disabled)
    }
}

struct ROCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Task { await model.updater.check() } }
                .disabled(model.updater.busy)
            Toggle("Check for Updates Automatically", isOn: Bindable(model.updater).automatic)
        }
        CommandGroup(after: .appSettings) {
            Button("Open Config File") { model.openConfigFile() }
                .keyboardShortcut(",", modifiers: [.command, .option])
            Button("Reveal Config File in Finder") { model.revealConfigFile() }
            Button("Reload Config") { model.loadConfig() }
                .keyboardShortcut("r", modifiers: [.command, .option])
        }
        CommandGroup(after: .sidebar) {
            Button(model.workspace.left.showHidden ? LocalizedStringKey("Hide Hidden Files") : LocalizedStringKey("Show Hidden Files")) { model.toggleHidden() }
                .keyboardShortcut(".", modifiers: [.command, .shift])
            Divider()
            Button("Next Button Bank") { model.nextBank() }
                .keyboardShortcut("]", modifiers: .command)
            Button("Previous Button Bank") { model.previousBank() }
                .keyboardShortcut("[", modifiers: .command)
            Divider()
        }
        CommandMenu("Go") {
            Button("Parent") { model.parent(model.workspace.activeSide) }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Button("Root") { model.root(model.workspace.activeSide) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .shift])
            Button("Home") { model.go(model.workspace.activeSide, to: FileManager.default.homeDirectoryForCurrentUser) }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            Divider()
            Button("Reload") { model.reload(model.workspace.activeSide) }
                .keyboardShortcut("r", modifiers: .command)
            Button("Update All") { model.reloadBoth() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Divider()
            Button("Switch Active Pane") { model.switchActive() }
                .keyboardShortcut(.tab, modifiers: .control)
            Button("Previous Directory") { model.runFunction(.current) }
                .keyboardShortcut("[", modifiers: [.command, .option])
            Divider()
            ForEach(0..<10, id: \.self) { i in
                let title = i < model.config.hotDirs.count ? String(localized: "Hot Dir \(i + 1): \(model.config.hotDirs[i])")
                    : String(localized: "Hot Dir \(i + 1)")
                Button(title) { model.hotDir(i) }
                    .keyboardShortcut(KeyEquivalent(Character(String((i + 1) % 10))), modifiers: .command)
                    .disabled(i >= model.config.hotDirs.count)
            }
        }
        CommandMenu("Functions") {
            Button("Copy") { model.runFunction(.copy) }.keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(0xF708)!)), modifiers: [])
            Button("Move") { model.runFunction(.move) }.keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(0xF709)!)), modifiers: [])
            Button("Make Directory") { model.runFunction(.makedir) }.keyboardShortcut("n", modifiers: [.command, .shift])
            // ⌘⌫ is handled by the lists only, so it never deletes while typing a path.
            Button("Delete (⌘⌫ in a list)") { model.runFunction(.delete) }
            Button("Rename") { model.runFunction(.rename) }
            Button("Duplicate") { model.runFunction(.dup) }.keyboardShortcut("d", modifiers: .command)
            Divider()
            Button("Select by Name…") { model.runFunction(.byname) }.keyboardShortcut("=", modifiers: .command)
            Button("Select Updates") { model.runFunction(.update) }
            Button("Compare Panes") { model.runFunction(.compare) }
            Button("Invert Selection") { model.runFunction(.toggle) }.keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Count Bytes") { model.runFunction(.bytes) }.keyboardShortcut("b", modifiers: [.command, .shift])
            Button("Fits on Target?") { model.runFunction(.fit) }
            Divider()
            Button("Info") { model.runFunction(.info) }.keyboardShortcut("i", modifiers: .command)
            Button("Disk Info") { model.runFunction(.disk) }
            Button("Permissions…") { model.runFunction(.protect) }
            Button("Tags…") { model.runFunction(.tags) }.keyboardShortcut("t", modifiers: [.command, .option])
            Button("Set Date…") { model.runFunction(.setdate) }
            Button("Touch") { model.runFunction(.touch) }
            Divider()
            Button("List Archive") { model.runFunction(.listarc) }
            Button("Extract Archive") { model.runFunction(.unarc) }
            Divider()
            Button("Swap Panes") { model.runFunction(.lswap) }.keyboardShortcut("u", modifiers: .command)
            Button("Same Directory in Other Pane") { model.runFunction(.lcopy) }.keyboardShortcut("=", modifiers: [.command, .option])
            Button(model.folded == nil ? LocalizedStringKey("Fold Other Pane") : LocalizedStringKey("Unfold Pane")) { model.runFunction(.lfold) }
            Button("Change Sort") { model.runFunction(.change) }
            Divider()
            Button("Quick Look") { model.runFunction(.quicklook) }.keyboardShortcut("y", modifiers: .command)
            Button("Reveal in Finder") { model.runFunction(.reveal) }.keyboardShortcut("r", modifiers: [.command, .option, .shift])
            Button("Open Terminal Here") { model.runFunction(.terminal) }
        }
        CommandMenu("User") {
            ForEach(Array(model.config.menu.enumerated()), id: \.offset) { _, item in
                Button(item.label) { model.run(item.action) }
            }
            if !model.config.hotKeys.isEmpty {
                Divider()
                ForEach(Array(model.config.hotKeys.enumerated()), id: \.offset) { _, hk in
                    let combo = KeyCombo(hk.key)
                    Button(Self.title(hk)) { model.run(hk.action) }
                        .keyboardShortcut(combo?.shortcut)
                }
            }
            if model.config.menu.isEmpty && model.config.hotKeys.isEmpty {
                Text("Add items in Settings › Menu & Keys")
            }
        }
        CommandGroup(replacing: .help) {
            Button("RO Help") { model.runFunction(.help) }
                .keyboardShortcut("?", modifiers: .command)
        }
    }

    static func title(_ hk: HotKey) -> String {
        switch hk.action {
        case .function(let f): f.uppercased()
        case .command(let c): c
        case .none: hk.key
        }
    }
}

/// Quit confirmation (QUITVERIFY) and quit with the window.
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel? {
        didSet {
            if let model, !pending.isEmpty { model.openExternal(pending); pending = [] }
        }
    }
    /// Items opened before the window was there.
    private var pending: [URL] = []

    /// Dock drop, "Open With › RO" and `ro://` links.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let model { model.openExternal(urls) } else { pending += urls }
    }

    /// Asks the app to quit; returns only if the quit was cancelled. Replaced in tests.
    var terminate: @MainActor () -> Void = { NSApp.terminate(nil) }
    /// Brings the main window back. Replaced in tests.
    lazy var reopenMain: @MainActor () -> Void = { [weak self] in self?.model?.openWindowAction?(id: "main") }
    /// The quit requester is up.
    private var asking = false
    private var closeObserver: NSObjectProtocol?

    /// Not "quit after the last window closed": the requester's own window is the last
    /// one to close after *Cancel*, and that asked again, endlessly. The main window
    /// quits RO instead (`mainWindowClosed`).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Closing the main window quits RO, as on the Amiga – asking first with QUITVERIFY.
    /// If the quit is cancelled, the window comes back.
    func mainWindowClosed() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            terminate()
            reopenMain()
        }
    }

    /// While hosting unit tests: no Dock icon, no windows, no stolen focus.
    func applicationWillFinishLaunching(_ notification: Notification) {
        if AppModel.isRunningTests { NSApp.setActivationPolicy(.prohibited) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard AppModel.isRunningTests else {
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
                let window = note.object as? NSWindow
                MainActor.assumeIsolated {
                    guard let self, let window, window === self.model?.mainWindow else { return }
                    self.mainWindowClosed()
                }
            }
            return
        }
        DispatchQueue.main.async { NSApp.windows.forEach { $0.orderOut(nil) } }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, !model.updater.installing else { return .terminateNow }
        let running = !model.operations.isEmpty
        guard model.config.general.quitVerify || running else { return .terminateNow }
        guard !asking else { return .terminateCancel }
        asking = true
        defer { asking = false }
        let alert = NSAlert()
        alert.messageText = String(localized: "Quit RO?")
        if running { alert.informativeText = "A file operation is still running and will be cancelled." }
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal(centeredOn: model.mainWindow) == .alertFirstButtonReturn else { return .terminateCancel }
        model.operations.forEach { $0.cancel() }
        return .terminateNow
    }
}
