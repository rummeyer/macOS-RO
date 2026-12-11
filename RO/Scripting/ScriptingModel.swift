import Foundation
import ROCore

/// What scripts can ask of RO – the replacement for RO's ARexx port (`LOAD`, `PATH`,
/// `GETENTRY`, `FUNCTION`, `COMMAND`), used by the App Intents and by `ro://` links.
extension AppModel {
    /// The app's model, for App Intents and links. Set as the app starts.
    static weak var current: AppModel?

    /// The model an intent works on; waits for the start directories, as the intent
    /// may just have launched RO.
    static func forScripting() async throws -> AppModel {
        guard let model = current else { throw ScriptError.notReady }
        await model.startup?.value
        return model
    }

    func resolve(_ side: ScriptSide) -> Side { side.resolve(active: workspace.activeSide) }

    /// LOAD: loads a directory into a pane. `~` is expanded, relative paths are taken from
    /// that pane's directory; no completion, scripts mean what they say.
    @discardableResult
    func scriptLoad(_ side: ScriptSide, path: String) async throws -> URL {
        let s = resolve(side)
        let pane = workspace.pane(s)
        let url = PathResolver.expand(path, relativeTo: pane.url)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            workspace.status = String(ro: "Directory not found: \(path)")
            throw ScriptError.notADirectory(path)
        }
        await load(s, url)
        guard let loaded = pane.url, loaded == url.standardizedFileURL else {
            throw ScriptError.notADirectory(path)
        }
        return loaded
    }

    /// SIDE: makes a pane the active one and returns which it is.
    @discardableResult
    func scriptActivate(_ side: ScriptSide) -> Side {
        let s = resolve(side)
        activate(s)
        focusActivePane()
        return s
    }

    /// PATH: the directory a pane shows.
    func scriptPath(_ side: ScriptSide) throws -> URL {
        guard let url = workspace.pane(resolve(side)).url else { throw ScriptError.noDirectory }
        return url
    }

    /// GETENTRY: the selected entries of a pane (all of them; the selection stays).
    func scriptSelection(_ side: ScriptSide, kind: ScriptEntryKind) -> [URL] {
        workspace.pane(resolve(side)).selectedEntries.filter(kind.includes).map(\.url)
    }

    /// BYNAME without the requester: adds the matching entries to the selection.
    @discardableResult
    func scriptSelect(_ side: ScriptSide, pattern: String, filesOnly: Bool = false) -> Int {
        let n = workspace.pane(resolve(side)).select(matching: pattern, filesOnly: filesOnly)
        workspace.status = n == 1 ? String(ro: "1 entry matches \(pattern)") : String(ro: "\(n) entries match \(pattern)")
        return n
    }

    /// FUNCTION: runs an internal function, as a button would.
    @discardableResult
    func scriptFunction(_ name: String) throws -> ROFunction {
        let f: ROFunction
        do { f = try ROFunction.scripted(name) } catch {
            workspace.status = error.message
            throw error
        }
        runFunction(f)
        return f
    }

    /// COMMAND: runs a shell command with RO's placeholders, as a button would – shown in
    /// the status bar and the output window like any command. `files` (paths) replace the
    /// selection for `%f`/`%F`. Returns the command's output.
    func scriptCommand(_ command: String, files: [String] = []) async throws -> String {
        let urls = files.isEmpty ? nil : files.map { PathResolver.expand($0, relativeTo: workspace.active.url) }
        guard let task = runCommand(command, files: urls) else {
            throw ScriptError.commandFailed(workspace.status)
        }
        guard let result = await task.value else { throw ScriptError.commandFailed(L10n.text("cancelled")) }
        guard result.succeeded else {
            let detail = result.output.split(separator: "\n").last.map { ": \($0)" } ?? ""
            throw ScriptError.commandFailed("exit \(result.status)\(detail)")
        }
        return result.output
    }

    /// A `ro://` link (see `ScriptURLRequest`). Errors go to the status bar.
    func openScriptURL(_ url: URL) {
        let request: ScriptURLRequest
        do { request = try ScriptURLRequest(url) } catch {
            workspace.status = error.message
            return
        }
        Task {
            await startup?.value
            switch request {
            case .load(let side, let path): _ = try? await scriptLoad(side, path: path)
            case .select(let side, let pattern): scriptSelect(side, pattern: pattern)
            case .function(let f): runFunction(f)
            case .activate(let side): scriptActivate(side)
            }
        }
    }
}
