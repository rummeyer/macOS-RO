import AppKit
import ROCore

/// Looks for a newer RO on GitHub (from the menu, or once a day at launch),
/// and on request downloads it, checks its signature, puts it in place of
/// this copy and relaunches. The decisions are in `ROCore.Updates`.
@MainActor
@Observable
final class Updater {
    private static let autoKey = "checkForUpdatesAutomatically"
    private static let lastKey = "lastUpdateCheck"

    /// The app's preference (not RO's config file): on unless turned off.
    var automatic: Bool {
        get { access(keyPath: \.automatic); return UserDefaults.standard.object(forKey: Self.autoKey) as? Bool ?? true }
        set { withMutation(keyPath: \.automatic) { UserDefaults.standard.set(newValue, forKey: Self.autoKey) } }
    }

    private(set) var busy = false
    /// Set while RO quits to install an update: no quit question then.
    private(set) var installing = false

    weak var model: AppModel?

    static var current: AppVersion {
        AppVersion(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") ?? AppVersion("0")!
    }

    /// At launch: at most once a day, quietly unless there is an update.
    func launchCheck() {
        guard automatic else { return }
        let last = UserDefaults.standard.object(forKey: Self.lastKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 24 * 3600 else { return }
        Task { await check(quietly: true) }
    }

    /// From the menu: always says what it found.
    func check(quietly: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let update = try await Updates.check(current: Self.current)
            UserDefaults.standard.set(Date(), forKey: Self.lastKey)
            if let update {
                offer(update)
            } else if !quietly {
                let alert = NSAlert()
                alert.messageText = String(localized: "RO is up to date.")
                alert.informativeText = String(localized: "Version \(Self.current.description) is the newest.")
                alert.runModal(centeredOn: model?.mainWindow)
            }
        } catch {
            if !quietly { fail(error) }
        }
    }

    private func offer(_ update: AvailableUpdate) {
        let alert = NSAlert()
        alert.messageText = String(localized: "RO \(update.version.description) is available.")
        alert.informativeText = String(localized: "You have \(Self.current.description). Install it now? RO quits and starts again.")
        alert.addButton(withTitle: String(localized: "Install and Relaunch"))
        alert.addButton(withTitle: String(localized: "Release Notes"))
        alert.addButton(withTitle: String(localized: "Later"))
        switch alert.runModal(centeredOn: model?.mainWindow) {
        case .alertFirstButtonReturn: Task { await install(update) }
        case .alertSecondButtonReturn: NSWorkspace.shared.open(update.page)
        default: break
        }
    }

    func install(_ update: AvailableUpdate) async {
        if let model, !model.operations.isEmpty {
            fail(String(localized: "A file operation is still running. Install the update when it is done."))
            return
        }
        busy = true
        defer { busy = false }
        model?.workspace.status = String(ro: "Downloading RO \(update.version.description)…")
        do {
            let running = Bundle.main.bundleURL
            let (app, folder) = try await Updates.download(update, like: running)
            // A copy started during the download must not be cut off by the quit.
            if let model, !model.operations.isEmpty {
                try? FileManager.default.removeItem(at: folder)
                model.workspace.status = ""
                fail(String(localized: "A file operation is still running. Install the update when it is done."))
                return
            }
            _ = try Updates.startSwap(old: running, new: app, pid: ProcessInfo.processInfo.processIdentifier,
                                      cleanup: folder)
            installing = true
            NSApp.terminate(nil)
        } catch {
            model?.workspace.status = ""
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        fail((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
    }

    private func fail(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "The update did not work.")
        alert.informativeText = message
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Open Releases Page"))
        if alert.runModal(centeredOn: model?.mainWindow) == .alertSecondButtonReturn { NSWorkspace.shared.open(Updates.releasesPage) }
    }
}
