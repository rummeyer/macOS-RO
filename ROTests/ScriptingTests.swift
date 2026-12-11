import Foundation
import Testing
import ROCore
@testable import RO

/// The ARexx replacement: what App Intents and ro:// links ask of the model.
@MainActor
struct ScriptingTests {
    @Test func loadAndPath() async throws {
        let h = await Harness()
        let sub = h.scratch.dir("right/sub")
        let loaded = try await h.model.scriptLoad(.inactive, path: sub.path)
        #expect(same(loaded, sub) && same(h.rightPane.url, sub))
        #expect(h.model.workspace.activeSide == .left)
        #expect(same(try h.model.scriptPath(.active), h.left))
        #expect(same(try h.model.scriptPath(.right), sub))

        // Relative to the pane's own directory.
        try await h.model.scriptLoad(.right, path: "..")
        #expect(same(h.rightPane.url, h.right))

        await #expect(throws: ScriptError.notADirectory("/nonexistent-RO-dir")) {
            try await h.model.scriptLoad(.left, path: "/nonexistent-RO-dir")
        }
        let file = h.scratch.file("left/f.txt")
        await #expect(throws: ScriptError.notADirectory(file.path)) { try await h.model.scriptLoad(.left, path: file.path) }
        #expect(same(h.leftPane.url, h.left))
    }

    @Test func activatePane() async {
        let h = await Harness()
        #expect(h.model.workspace.activeSide == .left)
        #expect(h.model.scriptActivate(.inactive) == .right)
        #expect(h.model.workspace.activeSide == .right)
        #expect(h.model.scriptActivate(.right) == .right)
        #expect(h.model.scriptActivate(.left) == .left && h.model.workspace.activeSide == .left)
    }

    @Test func selectionAndPattern() async {
        let h = await Harness()
        h.scratch.file("left/a.jpg")
        h.scratch.file("left/b.txt")
        h.scratch.dir("left/pics.jpg")
        await h.refresh()
        #expect(h.model.scriptSelect(.active, pattern: "*.jpg", filesOnly: true) == 1)
        #expect(h.model.workspace.status == "1 entry matches *.jpg")
        #expect(h.model.scriptSelect(.left, pattern: "*.jpg") == 2)
        #expect(h.model.scriptSelection(.left, kind: .any).map(\.lastPathComponent).sorted() == ["a.jpg", "pics.jpg"])
        #expect(h.model.scriptSelection(.left, kind: .files).map(\.lastPathComponent) == ["a.jpg"])
        #expect(h.model.scriptSelection(.left, kind: .dirs).map(\.lastPathComponent) == ["pics.jpg"])
        #expect(h.model.scriptSelection(.inactive, kind: .any).isEmpty)
        // GETENTRY leaves the selection alone.
        #expect(h.leftPane.selection.count == 2)
    }

    @Test func functions() async throws {
        let h = await Harness()
        h.scratch.file("left/a")
        h.scratch.file("left/b")
        await h.refresh()
        #expect(try h.model.scriptFunction("ALL") == .all)
        #expect(h.leftPane.selection == ["a", "b"])
        #expect(throws: ScriptError.unknownFunction("frob")) { try h.model.scriptFunction("frob") }
        #expect(h.model.workspace.status == "Unknown function: frob")
        #expect(throws: ScriptError.droppedFunction("reboot")) { try h.model.scriptFunction("reboot") }
    }

    @Test func commands() async throws {
        let h = await Harness()
        let f = h.scratch.file("left/x y.txt", "content")
        #expect(try await h.model.scriptCommand("cat %f", files: [f.path]) == "content")
        #expect(h.model.workspace.status.hasPrefix("Done: cat "))
        #expect(try await h.model.scriptCommand("echo %p") == h.left.path + "\n")
        await #expect(throws: ScriptError.commandFailed("exit 3: oops")) {
            try await h.model.scriptCommand("echo oops; exit 3")
        }
        // A per-file command with nothing selected.
        await #expect(throws: ScriptError.commandFailed("Nothing selected")) { try await h.model.scriptCommand("cat %f") }
    }

    @Test func links() async {
        let h = await Harness()
        let sub = h.scratch.dir("left/sub")
        h.scratch.file("left/keep")
        await h.refresh()
        h.model.openExternal([URL(string: "ro://load?side=right&path=\(sub.path)")!])
        await eventually("the link to load") { same(h.rightPane.url, sub) }

        h.model.openExternal([URL(string: "ro://select?pattern=k*")!])
        await eventually("the link to select") { h.leftPane.selection == ["keep"] }

        h.model.openExternal([URL(string: "ro://function?name=delete")!])
        #expect(h.model.workspace.status == "DELETE cannot be run from a link")
        try? await Task.sleep(for: .milliseconds(100))
        #expect(h.scratch.exists("left/keep"))

        h.model.openExternal([URL(string: "ro://format?disk=all")!])
        #expect(h.model.workspace.status == "Unknown RO link: ro://format?disk=all")
        #expect(h.spy.opened.isEmpty)
    }
}

/// The App Intents themselves. They work on `AppModel.current`, so they run one at a time.
@MainActor @Suite(.serialized)
struct IntentTests {
    func with(_ h: Harness, _ body: () async throws -> Void) async rethrows {
        let previous = AppModel.current
        AppModel.current = h.model
        defer { AppModel.current = previous }
        try await body()
    }

    @Test func intentsDriveTheModel() async throws {
        let h = await Harness()
        let sub = h.scratch.dir("right/sub")
        h.scratch.file("right/sub/a.jpg")
        h.scratch.file("right/sub/b.txt")
        try await with(h) {
            var load = LoadDirectoryIntent()
            load.path = sub.path
            load.pane = .right
            _ = try await load.perform()
            #expect(same(h.rightPane.url, sub))

            var select = SelectByPatternIntent()
            select.pattern = "*.jpg"
            select.pane = .inactive
            select.filesOnly = false
            _ = try await select.perform()
            #expect(h.rightPane.selection == ["a.jpg"])

            var function = RunFunctionIntent()
            function.name = "ractive"
            _ = try await function.perform()
            #expect(h.model.workspace.activeSide == .right)

            function.name = "shrink"
            await #expect(throws: ScriptError.droppedFunction("shrink")) { _ = try await function.perform() }

            var command = RunCommandIntent()
            command.command = "touch %t/made-by-intent"
            command.files = []
            _ = try await command.perform()
            #expect(h.scratch.exists("left/made-by-intent"))

            var path = GetPanePathIntent()
            path.pane = .left
            _ = try await path.perform()
            var selection = GetSelectionIntent()
            selection.pane = .active
            selection.kind = .files
            _ = try await selection.perform()
        }
    }

    @Test func noModelNoScripting() async {
        let previous = AppModel.current
        AppModel.current = nil
        defer { AppModel.current = previous }
        await #expect(throws: ScriptError.notReady) { _ = try await GetPanePathIntent().perform() }
    }

    @Test func paneParameterMatchesScriptSide() {
        #expect(PaneParameter.allCases.map(\.side) == [.active, .inactive, .left, .right])
        #expect(EntryKindParameter.allCases.map(\.kind) == [.any, .files, .dirs])
        #expect(PaneParameter.caseDisplayRepresentations.count == PaneParameter.allCases.count)
    }
}
