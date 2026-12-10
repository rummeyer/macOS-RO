import AppKit
import Testing
import ROCore
@testable import RO

/// A temporary directory, removed when the value goes away.
nonisolated final class Scratch: @unchecked Sendable {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("ROTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult
    func file(_ path: String, _ text: String = "x", date: Date? = nil) -> URL {
        let u = url.appendingPathComponent(path)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: u)
        if let date { try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: u.path) }
        return u
    }

    @discardableResult
    func dir(_ path: String) -> URL {
        let u = url.appendingPathComponent(path, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: url.appendingPathComponent(path).path) }
    func read(_ path: String) -> String? { try? String(contentsOf: url.appendingPathComponent(path), encoding: .utf8) }
}

/// Records what the model asks of macOS instead of doing it.
@MainActor
final class SystemSpy {
    var opened: [URL] = []
    var openedWith: [([URL], URL)] = []
    var revealed: [[URL]] = []
    var quickLooked: [[URL]] = []
    var terminals: [(String, URL)] = []
    var terminalResult = CommandResult(status: 0, output: "")
    var quits = 0
    var abouts = 0
    var activations = 0
    var appActive = true
    var attention: [NSApplication.RequestUserAttentionType] = []
    var trashed: [URL] = []
    /// The hot keys of each registration, and the key texts to report as taken.
    var registeredHotKeys: [[HotKey]] = []
    var takenHotKeys: [String] = []
    var hotKeyPressed: (@MainActor (ButtonAction) -> Void)?

    var actions: SystemActions {
        SystemActions(
            open: { [self] in opened.append($0) },
            openWith: { [self] in openedWith.append(($0, $1)) },
            reveal: { [self] in revealed.append($0) },
            quickLook: { [self] in quickLooked.append($0) },
            terminal: { [self] app, dir in terminals.append((app, dir)); return terminalResult },
            quit: { [self] in quits += 1 },
            about: { [self] in abouts += 1 },
            activate: { [self] in activations += 1 },
            isActive: { [self] in appActive },
            requestAttention: { [self] in attention.append($0) },
            registerHotKeys: { [self] keys, pressed in
                registeredHotKeys.append(keys)
                hotKeyPressed = pressed
                return takenHotKeys
            })
    }
}

/// Fake Trash: moves items into a folder of the scratch directory.
nonisolated final class FakeTrash: @unchecked Sendable {
    let folder: URL
    private let lock = NSLock()
    private var _items: [URL] = []
    var items: [URL] { lock.withLock { _items } }

    init(in scratch: Scratch) { folder = scratch.dir(".Trash") }

    var closure: @Sendable (URL) throws -> Void {
        { [self] url in
            let dst = folder.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try FileManager.default.moveItem(at: url, to: dst)
            lock.withLock { _items.append(url) }
        }
    }
}

/// A model on a scratch directory: config file inside it, nothing loaded at start.
@MainActor
struct Harness {
    let scratch = Scratch()
    let spy = SystemSpy()
    let trash: FakeTrash
    let model: AppModel
    let left: URL
    let right: URL

    /// - Parameter config: written before the model starts; nil = defaults.
    init(config: ROConfig? = nil) async {
        trash = FakeTrash(in: scratch)
        left = scratch.dir("left")
        right = scratch.dir("right")
        let configURL = scratch.url.appendingPathComponent("cfg/config.json")
        var c = config ?? ROConfig.defaults
        // Never open apps from tests: filetypes run harmless commands.
        if config == nil {
            c.fileTypes.text = "touch %t/opened-text"
            c.fileTypes.binary = "touch %t/opened-binary"
            c.fileTypes.default = "touch %t/opened-default"
            c.fileTypes.custom = []
            c.delete.verify = false
            c.copy.checkFit = false
        }
        try? ConfigStore.save(c, to: configURL)
        model = AppModel(configURL: configURL, loadStartDirectories: false, system: spy.actions, trash: trash.closure)
        await model.load(.left, left)
        await model.load(.right, right)
        model.activate(.left)
    }

    var leftPane: Pane { model.workspace.left }
    var rightPane: Pane { model.workspace.right }

    /// Reloads both panes and waits for it.
    func refresh() async {
        await model.load(.left, leftPane.url ?? left)
        await model.load(.right, rightPane.url ?? right)
    }

    /// Selects entries by name in a pane (after a refresh).
    func select(_ names: Set<String>, in side: Side = .left) async {
        await refresh()
        model.workspace.pane(side).selection = names
    }
}

/// Waits until `condition` holds (or fails after `timeout`).
@MainActor
func eventually(_ what: String = "condition", timeout: Double = 10,
                _ condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let end = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > end {
            Issue.record("Timed out waiting for \(what)", sourceLocation: sourceLocation)
            return
        }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

/// Waits for the next prompt and answers it.
@MainActor
@discardableResult
func answer(_ model: AppModel, title: String? = nil, _ answer: (Prompt) -> Prompt.Answer,
            sourceLocation: SourceLocation = #_sourceLocation) async -> Prompt? {
    await eventually("a prompt\(title.map { " “\($0)”" } ?? "")", { !model.prompts.isEmpty }, sourceLocation: sourceLocation)
    guard let p = model.prompts.first else { return nil }
    if let title { #expect(p.title.hasPrefix(title), sourceLocation: sourceLocation) }
    p.finish(answer(p))
    await eventually("the prompt to close", { !model.prompts.contains { $0.id == p.id } }, sourceLocation: sourceLocation)
    return p
}

/// Waits for the file operation just started (it may still be in a Task
/// that asks questions first) and for everything queued after it.
@MainActor
func settle(_ model: AppModel, grace: Double = 0.5) async {
    let before = model.operationChain
    // Give a Task that is about to queue an operation time to do so.
    let end = Date().addingTimeInterval(grace)
    while model.operationChain == before && model.operations.isEmpty && Date() < end {
        try? await Task.sleep(for: .milliseconds(10))
    }
    while let chain = model.operationChain {
        await chain.value
        if model.operationChain == chain { break }
    }
    await eventually("operations to finish", { model.operations.isEmpty })
    // Reloads started by finished operations.
    try? await Task.sleep(for: .milliseconds(50))
}

/// Same file system location, ignoring /private and trailing slashes.
func same(_ a: URL?, _ b: URL?) -> Bool {
    guard let a, let b else { return a == nil && b == nil }
    return a.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path
}

/// A synthetic key event – handed to the model directly, never posted to the system.
@MainActor
func key(_ code: UInt16, _ chars: String = "", _ mods: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: 0,
                     context: nil, characters: chars, charactersIgnoringModifiers: chars,
                     isARepeat: false, keyCode: code)!
}
