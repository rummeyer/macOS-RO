import Foundation
import Testing
import ROCore
@testable import RO

@MainActor
struct FunctionDispatchTests {
    private func filled() async -> Harness {
        let h = await Harness()
        h.scratch.file("left/a.txt")
        h.scratch.file("left/b.jpg")
        h.scratch.dir("left/c")
        await h.refresh()
        return h
    }

    @Test func selectionFunctions() async {
        let h = await filled()
        h.model.run(.function("all"))
        #expect(h.leftPane.selection == ["a.txt", "b.jpg", "c"])
        h.model.run(.function("reverse"))   // RO alias of TOGGLE
        #expect(h.leftPane.selection.isEmpty)
        h.model.run(.function("toggle"))
        #expect(h.leftPane.selection.count == 3)
        h.model.run(.function("NONE"))
        #expect(h.leftPane.selection.isEmpty)
    }

    @Test func unknownDroppedAndEmptyActions() async {
        let h = await filled()
        h.model.run(.function("frobnicate"))
        #expect(h.model.workspace.status == "Unknown function: frobnicate")
        h.model.run(.function("reboot"))
        #expect(h.model.workspace.status == "REBOOT does not exist on macOS")
        h.model.workspace.status = "unchanged"
        h.model.run(.none)
        #expect(h.model.workspace.status == "unchanged")
    }

    @Test func filesDroppedOnButtons() async throws {
        let h = await filled()
        // A command runs on exactly the dropped files.
        let a = h.left.appendingPathComponent("a.txt")
        await h.model.runDropped(.command("touch %f.done"), files: [a])
        #expect(FileManager.default.fileExists(atPath: a.path + ".done"))
        // A function: the active pane shows their folder and selects them.
        h.scratch.file("other/x.txt")
        h.scratch.file("other/y.txt")
        let other = h.scratch.url.appendingPathComponent("other")
        await h.model.runDropped(.function("none"), files: [other.appendingPathComponent("x.txt")])
        #expect(h.leftPane.url?.standardizedFileURL == other.standardizedFileURL)
        await h.model.runDropped(.function("toggle"), files: [other.appendingPathComponent("x.txt")])
        #expect(h.leftPane.selection == ["y.txt"])  // x was selected, TOGGLE reversed it
        // Files from two folders can't be one selection.
        await h.model.runDropped(.function("copy"), files: [a, other.appendingPathComponent("y.txt")])
        #expect(h.model.workspace.status == "Drop files from one folder on COPY")
    }

    @Test func pagesAndSort() async {
        let h = await filled()
        h.model.runFunction(.buffers); #expect(h.leftPane.page == .buffers)
        h.model.runFunction(.volumes); #expect(h.leftPane.page == .volumes)
        h.model.runFunction(.directory); #expect(h.leftPane.page == .directory)
        let before = h.leftPane.sort.key
        h.model.runFunction(.change)
        #expect(h.leftPane.sort.key != before)
        #expect(h.model.workspace.status.hasPrefix("Sorted by"))
    }

    @Test func sideFunctions() async {
        let h = await filled()
        h.model.runFunction(.ractive); #expect(h.model.workspace.activeSide == .right)
        h.model.runFunction(.lactive); #expect(h.model.workspace.activeSide == .left)

        let sub = h.scratch.dir("right/sub")
        await h.model.load(.right, sub)
        h.model.runFunction(.rparent)
        await eventually { same(h.rightPane.url, h.right) }
        await h.model.load(.left, h.scratch.dir("left/c"))
        h.model.runFunction(.lparent)
        await eventually { same(h.leftPane.url, h.left) }
        h.model.runFunction(.parent)
        await eventually { same(h.leftPane.url, h.scratch.url) }

        h.scratch.file("right/fresh")
        h.model.runFunction(.rreload)
        await eventually { h.rightPane.entry(named: "fresh") != nil }
        h.scratch.file("fresh")   // the left pane shows the scratch root now
        h.model.runFunction(.lreload)
        h.model.runFunction(.reload)
        await eventually { h.leftPane.entry(named: "fresh") != nil }

        h.model.runFunction(.lroot)
        h.model.runFunction(.rroot)
        h.model.runFunction(.root)
        await eventually { !same(h.leftPane.url, h.scratch.url) && !same(h.rightPane.url, h.right) }
    }

    @Test func paneFunctions() async {
        let h = await filled()
        h.model.runFunction(.lcopy)
        await eventually { same(h.rightPane.url, h.left) }
        await h.model.load(.right, h.right)
        await eventually { same(h.rightPane.url, h.right) }
        h.model.runFunction(.lswap)
        await eventually { same(h.leftPane.url, h.right) && same(h.rightPane.url, h.left) }
        h.model.runFunction(.lfold)
        #expect(h.model.folded == .right)
        h.model.runFunction(.lfold)
        #expect(h.model.folded == nil)
    }

    @Test func systemFunctions() async {
        let h = await filled()
        h.model.runFunction(.quit)
        h.model.runFunction(.about)
        #expect(h.spy.quits == 1 && h.spy.abouts == 1)

        h.model.runFunction(.reveal)
        #expect(same(h.spy.revealed.last?.first, h.left))
        h.leftPane.selection = ["a.txt"]
        h.model.runFunction(.reveal)
        #expect(h.spy.revealed.last?.map(\.lastPathComponent) == ["a.txt"])
        h.model.runFunction(.quicklook)
        #expect(h.spy.quickLooked.last?.map(\.lastPathComponent) == ["a.txt"])

        h.model.runFunction(.help)
        #expect(h.spy.openedWith.first?.0.first?.lastPathComponent == "Manual.md")
        #expect(h.spy.openedWith.first?.1.lastPathComponent == "TextEdit.app")
    }

    @Test func terminalSuccessAndFailure() async {
        let h = await filled()
        h.model.runFunction(.terminal)
        await eventually { !h.spy.terminals.isEmpty }
        #expect(h.spy.terminals.first?.0 == "Terminal")
        #expect(same(h.spy.terminals.first?.1, h.left))

        h.spy.terminalResult = CommandResult(status: 1, output: "no such app")
        h.model.runFunction(.terminal)
        await eventually { h.model.workspace.status == "Cannot open Terminal: no such app" }
    }

    @Test func byNameRemembersThePattern() async {
        let h = await filled()
        h.model.runFunction(.byname)
        await answer(h.model, title: "Select by Name") { $0.text = "*.jpg"; return .text("*.jpg") }
        await eventually { h.leftPane.selection == ["b.jpg"] }
        #expect(h.model.workspace.status == "1 entry matches *.jpg")
        #expect(h.model.lastPattern == "*.jpg")
        h.model.runFunction(.byname)
        let p = await answer(h.model) { _ in .cancel }
        #expect(p?.text == "*.jpg")
    }

    @Test func updateSelectsNewAndNewer() async {
        let h = await Harness()
        let old = Date(timeIntervalSinceNow: -3600)
        h.scratch.file("left/same", date: old)
        h.scratch.file("right/same", date: old)
        h.scratch.file("left/newer", date: Date())
        h.scratch.file("right/newer", date: old)
        h.scratch.file("left/missing")
        await h.refresh()
        h.model.runFunction(.update)
        #expect(h.leftPane.selection == ["newer", "missing"])
        #expect(h.model.workspace.status.hasPrefix("2 entries"))
    }

    @Test func compareSelectsInBothPanes() async {
        let h = await Harness()
        let old = Date(timeIntervalSinceNow: -3600)
        h.scratch.file("left/same", date: old)
        h.scratch.file("right/same", date: old)
        h.scratch.file("left/size", "xx", date: old)
        h.scratch.file("right/size", "x", date: old)
        h.scratch.file("left/onlyleft")
        h.scratch.dir("right/onlyright")
        await h.refresh()
        h.model.run(.function("compare"))
        #expect(h.model.workspace.left.selection == ["size", "onlyleft"])
        #expect(h.model.workspace.right.selection == ["size", "onlyright"])
        #expect(h.model.workspace.status == "2 differ left, 2 right")
        h.scratch.file("left/size", "x", date: old)
        try? FileManager.default.removeItem(at: h.scratch.url.appendingPathComponent("left/onlyleft"))
        h.scratch.file("left/onlyright")   // a file against a directory still differs
        await h.refresh()
        h.model.runFunction(.compare)
        #expect(h.model.workspace.status == "1 differ left, 1 right")
        try? FileManager.default.removeItem(at: h.scratch.url.appendingPathComponent("left/onlyright"))
        h.scratch.dir("left/onlyright")
        await h.refresh()
        h.model.runFunction(.compare)
        #expect(h.model.workspace.status == "No differences")
        #expect(h.model.workspace.left.selection.isEmpty && h.model.workspace.right.selection.isEmpty)
    }

    @Test func bytesAndFit() async {
        let h = await Harness()
        h.scratch.file("left/d/one", String(repeating: "x", count: 1000))
        h.scratch.file("left/two", String(repeating: "y", count: 24))
        await h.select(["d", "two"])
        h.model.runFunction(.bytes)
        await eventually { h.model.workspace.status.hasPrefix("2 files, 1 dir,") }
        #expect(h.model.workspace.status.contains("1,024") || h.model.workspace.status.contains("1.024")
                || h.model.workspace.status.contains("1024"))
        h.model.runFunction(.fit)
        // Generous: volume queries are slow on CI runners with many parallel tests.
        await eventually("FIT", timeout: 30) { h.model.workspace.status.contains("fits on") }
        #expect(h.model.workspace.status.contains("fits on"), "status: \(h.model.workspace.status)")
    }

    @Test func emptySelectionMessages() async {
        let h = await Harness()
        for f in [ROFunction.bytes, .fit, .info, .protect, .tags, .copy, .delete, .rename, .dup, .setdate, .listarc] {
            h.model.workspace.status = ""
            h.model.runFunction(f)
            #expect(h.model.workspace.status == "Nothing selected", "\(f)")
        }
    }

    @Test func fitAndCopyNeedATarget() async {
        let h = await Harness()
        h.scratch.file("left/x")
        await h.select(["x"])
        let m = AppModel(configURL: h.scratch.url.appendingPathComponent("c3/config.json"), loadStartDirectories: false,
                         system: h.spy.actions)
        await m.load(.left, h.left)
        m.workspace.left.selection = ["x"]
        m.runFunction(.fit)
        #expect(m.workspace.status == "No target directory")
        m.runFunction(.copy)
        #expect(m.workspace.status == "No target directory")
    }

    @Test func infoShowsEachEntryAndCanStop() async {
        let h = await Harness()
        h.scratch.file("left/one", "1")
        h.scratch.file("left/two", "2")
        h.scratch.file("left/three", "3")
        try? FileManager.default.createSymbolicLink(at: h.left.appendingPathComponent("link"),
                                                    withDestinationURL: h.left.appendingPathComponent("one"))
        await h.select(["link", "one", "three"])
        h.model.runFunction(.info)
        let first = await answer(h.model) { _ in .button(1) }   // Show in Finder
        #expect(first?.message.contains("Link to:") == true)
        #expect(h.spy.revealed.count == 1)
        let second = await answer(h.model) { _ in .button(0) }
        #expect(second?.message.contains("Size:") == true)
        await answer(h.model) { _ in .cancel }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(h.model.prompts.isEmpty)
    }

    @Test func infoTextForFolders() async {
        let s = Scratch()
        s.file("d/a", "abc")
        let text = AppModel.infoText(s.url.appendingPathComponent("d"))
        #expect(text.contains("in 1 file, 0 folders"))
        #expect(text.contains("Access:"))
    }

    @Test func diskShowsTheVolume() async {
        let h = await Harness()
        h.model.runFunction(.disk)
        let p = await answer(h.model) { _ in .button(0) }
        #expect(p?.message.contains("Capacity:") == true)
        #expect(p?.message.contains("Format:") == true)
    }

    @Test func protectSetsPermissionsAndLock() async {
        let h = await Harness()
        let f = h.scratch.file("left/p.txt")
        await h.select(["p.txt"])
        h.model.runFunction(.protect)
        await answer(h.model, title: "Protect") { p in p.toggle = true; return .text("600") }
        await eventually { FileOperations.isLocked(f) }
        #expect(Permissions.of(f)?.string == "rw-------")

        h.model.runFunction(.protect)
        let p = await answer(h.model) { p in p.toggle = false; return .text("rw-r--r--") }
        #expect(p?.toggle == false)
        await eventually { !FileOperations.isLocked(f) }
        #expect(Permissions.of(f)?.string == "rw-r--r--")

        h.model.runFunction(.protect)
        await answer(h.model) { _ in .text("nonsense") }
        await eventually { h.model.workspace.status == "Invalid permissions: nonsense" }
        h.model.runFunction(.protect)
        await answer(h.model) { _ in .cancel }
    }

    @Test func tagsAreSet() async {
        let h = await Harness()
        let f = h.scratch.file("left/t.txt")
        await h.select(["t.txt"])
        h.model.runFunction(.tags)
        await answer(h.model, title: "Tags") { _ in .text("Red, Work") }
        await eventually { FileOperations.tags(of: f) == ["Red", "Work"] }
        h.model.runFunction(.note)   // never reached: NOTE is only an alias name
    }
}

private extension ROFunction {
    static var note: ROFunction { ROFunction(name: "note")! }
}
