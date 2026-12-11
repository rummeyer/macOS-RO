import AppKit
import ROCore

/// What RO asks of macOS outside its own windows: opening files and apps,
/// the Finder, Quick Look, the Terminal, quitting. The app uses `.live`;
/// tests replace it, so they never open anything on the desktop.
struct SystemActions {
    var open: @MainActor (URL) -> Void
    var openWith: @MainActor (_ files: [URL], _ app: URL) -> Void
    var reveal: @MainActor ([URL]) -> Void
    var quickLook: @MainActor ([URL]) -> Void
    var terminal: @MainActor (_ app: String, _ directory: URL) async -> CommandResult
    var quit: @MainActor () -> Void
    var about: @MainActor () -> Void
    var activate: @MainActor () -> Void
    var isActive: @MainActor () -> Bool
    var requestAttention: @MainActor (NSApplication.RequestUserAttentionType) -> Void
    /// Registers the config's global hot keys (replacing the previous ones); returns
    /// those that could not be registered, for the status bar.
    var registerHotKeys: @MainActor (_ hotKeys: [HotKey], _ pressed: @escaping @MainActor (ButtonAction) -> Void) -> [String]

    static let live = SystemActions(
        open: { NSWorkspace.shared.open($0) },
        openWith: { files, app in
            NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        },
        reveal: { NSWorkspace.shared.activateFileViewerSelecting($0) },
        quickLook: { QuickLook.shared.toggle($0) },
        terminal: { app, dir in
            await CommandRunner.run("open -a \(CommandTemplate.quote(app)) \(CommandTemplate.quote(dir.path))",
                                    in: nil, login: false)
        },
        quit: { NSApp.terminate(nil) },
        about: { NSApp.orderFrontStandardAboutPanel(options: [.credits: SystemActions.aboutCredits]) },
        activate: { NSApp.activate() },
        isActive: { NSApp.isActive },
        requestAttention: { _ = NSApp.requestUserAttention($0) },
        registerHotKeys: { hotKeys, pressed in
            // Never grab keys system-wide while hosting unit tests.
            guard !AppModel.isRunningTests else { return [] }
            let plan = GlobalHotKey.plan(hotKeys, layout: GlobalHotKeys.currentLayout())
            return plan.invalid + GlobalHotKeys.shared.register(plan.valid, pressed: pressed)
        })

    /// Credits in the About panel: the bundled fonts and their licences.
    @MainActor static var aboutCredits: NSAttributedString {
        let text = "Classic Amiga font: Workbench by Jens Kutílek, "
            + "licensed under the SIL Open Font License 1.1.\n"
            + "MagicWB font: XEN © 1992-97 Martin Huttenloher, used with his permission."
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        return NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centered,
        ])
    }
}
