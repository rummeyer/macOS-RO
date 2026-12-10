import AppKit
import Testing
import ROCore
@testable import RO

@MainActor
struct OperationTests {
    @Test func copyAndMove() async {
        let h = await Harness()
        h.scratch.file("left/a.txt", "A")
        h.scratch.file("left/b.txt", "B")
        await h.select(["a.txt"])
        h.model.runFunction(.copy)
        await settle(h.model)
        #expect(h.scratch.read("right/a.txt") == "A")
        #expect(h.scratch.exists("left/a.txt"))
        #expect(h.model.workspace.status == "COPY: 1 done")
        #expect(h.leftPane.selection.isEmpty)

        await h.select(["b.txt"])
        h.model.runFunction(.move)
        await settle(h.model)
        #expect(h.scratch.read("right/b.txt") == "B")
        #expect(!h.scratch.exists("left/b.txt"))
    }

    @Test func copyAsAndMoveAsAskForNames() async {
        let h = await Harness()
        h.scratch.file("left/a.txt", "A")
        h.scratch.file("left/b.txt", "B")
        await h.select(["a.txt"])
        h.model.runFunction(.copyas)
        await answer(h.model, title: "Copy As") { _ in .text("a2.txt") }
        await settle(h.model)
        await eventually { h.scratch.exists("right/a2.txt") }

        await h.select(["b.txt"])
        h.model.runFunction(.moveas)
        await answer(h.model, title: "Move As") { _ in .text("b2.txt") }
        await eventually { h.scratch.exists("right/b2.txt") && !h.scratch.exists("left/b.txt") }

        await h.select(["a.txt"])
        h.model.runFunction(.copyas)
        await answer(h.model) { _ in .cancel }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(h.model.operations.isEmpty)
    }

    @Test func conflictsAsk() async {
        let h = await Harness()
        for n in ["1", "2", "3"] {
            h.scratch.file("left/f\(n)", "new\(n)")
            h.scratch.file("right/f\(n)", "old\(n)")
        }
        await h.select(["f1", "f2", "f3"])
        h.model.runFunction(.copy)
        let p = await answer(h.model, title: "Replace") { _ in .button(0) }   // Replace f1
        #expect(p?.message.contains("already exists") == true)
        await answer(h.model) { _ in .button(1) }   // Skip f2
        await answer(h.model) { _ in .button(4) }   // Abort before f3
        await settle(h.model)
        #expect(h.scratch.read("right/f1") == "new1")
        #expect(h.scratch.read("right/f2") == "old2")
        #expect(h.scratch.read("right/f3") == "old3")
    }

    @Test func conflictsReplaceAllAndSkipAll() async {
        let h = await Harness()
        for n in ["1", "2"] {
            h.scratch.file("left/f\(n)", "new")
            h.scratch.file("right/f\(n)", "old")
        }
        await h.select(["f1", "f2"])
        h.model.runFunction(.copy)
        await answer(h.model) { _ in .button(2) }   // Replace All
        await settle(h.model)
        #expect(h.scratch.read("right/f1") == "new" && h.scratch.read("right/f2") == "new")

        h.scratch.file("left/f1", "newer")
        h.scratch.file("left/f2", "newer")
        await h.select(["f1", "f2"])
        h.model.runFunction(.copy)
        await answer(h.model) { _ in .button(3) }   // Skip All
        await settle(h.model)
        #expect(h.scratch.read("right/f1") == "new")
    }

    @Test func errorsAskToSkipRetryOrAbort() async throws {
        let h = await Harness()
        h.scratch.file("left/x", "data")
        let locked = h.scratch.dir("right/ro")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        await h.model.load(.right, locked)
        await h.select(["x"])
        h.model.runFunction(.copy)
        let p = await answer(h.model, title: "Error") { _ in .button(1) }   // Retry
        #expect(p?.buttons == ["Skip", "Retry", "Abort"])
        await answer(h.model, title: "Error") { _ in .button(0) }          // Skip
        await settle(h.model)
        #expect(h.model.workspace.status.contains("failed") || h.model.workspace.status.contains("skipped"))

        h.model.runFunction(.copy)
        await answer(h.model, title: "Error") { _ in .cancel }             // Abort
        await settle(h.model)
    }

    @Test func checkFitAsksWhenTooBig() async throws {
        var c = ROConfig.defaults
        c.copy.checkFit = true
        c.delete.verify = false
        let h = await Harness(config: c)
        // A sparse file bigger than any test machine's free space.
        let big = h.scratch.url.appendingPathComponent("left/huge.bin")
        FileManager.default.createFile(atPath: big.path, contents: nil)
        let fh = try FileHandle(forWritingTo: big)
        try fh.truncate(atOffset: 1 << 52)
        try fh.close()
        await h.select(["huge.bin"])
        h.model.runFunction(.copy)
        let p = await answer(h.model, title: "Not enough space") { _ in .cancel }
        #expect(p?.buttons.first == "Copy Anyway")
        await settle(h.model)
        #expect(h.model.workspace.status.contains("cancelled"))
        #expect(!h.scratch.exists("right/huge.bin"))
    }

    @Test func deleteToTheTrashAfterAsking() async {
        var c = ROConfig.defaults
        c.delete.verify = true
        let h = await Harness(config: c)
        h.scratch.file("left/a")
        h.scratch.file("left/b")
        await h.select(["a"])
        h.model.runFunction(.delete)
        await answer(h.model, title: "Move “a” to the Trash?") { _ in .cancel }
        #expect(h.scratch.exists("left/a"))

        await h.select(["a", "b"])
        h.model.runFunction(.delete)
        await answer(h.model, title: "Move 2 items") { _ in .button(0) }
        await settle(h.model)
        #expect(!h.scratch.exists("left/a") && !h.scratch.exists("left/b"))
        #expect(Set(h.trash.items.map(\.lastPathComponent)) == ["a", "b"])
        #expect(h.model.workspace.status == "TRASH: 2 done")
    }

    @Test func deletePermanentlyWhenTrashIsOff() async {
        var c = ROConfig.defaults
        c.delete.toTrash = false
        let h = await Harness(config: c)
        h.scratch.file("left/gone")
        await h.select(["gone"])
        h.model.runFunction(.delete)
        await answer(h.model, title: "Delete “gone” permanently?") { _ in .button(0) }
        await settle(h.model)
        #expect(!h.scratch.exists("left/gone"))
        #expect(h.trash.items.isEmpty)
        #expect(h.model.workspace.status == "DELETE: 1 done")
    }

    @Test func renameEachSelectedEntry() async {
        let h = await Harness()
        h.scratch.file("left/a")
        h.scratch.file("left/b")
        h.scratch.file("left/taken")
        await h.select(["a", "b"])
        h.model.runFunction(.rename)
        await answer(h.model, title: "Rename") { _ in .button(1) }   // One by One
        await answer(h.model, title: "Rename") { _ in .text("a1") }
        await answer(h.model, title: "Rename") { _ in .text("b") }   // unchanged
        await eventually { h.leftPane.selection == ["a1"] }
        #expect(h.scratch.exists("left/a1"))

        await h.select(["b"])
        h.model.runFunction(.rename)
        await answer(h.model) { _ in .text("taken") }
        await eventually { !h.model.workspace.status.isEmpty }
        #expect(h.scratch.exists("left/b"))

        h.model.runFunction(.rename)
        await answer(h.model) { _ in .cancel }
    }

    @Test func renameSeveralWithAPattern() async {
        let h = await Harness()
        h.scratch.file("left/IMG_1.jpg", "1")
        h.scratch.file("left/IMG_2.jpg", "2")
        h.scratch.file("left/notes.txt", "n")
        await h.select(["IMG_1.jpg", "IMG_2.jpg", "notes.txt"])
        h.model.runFunction(.rename)
        await answer(h.model, title: "Rename") { p in
            p.text = "IMG_#?.jpg"
            p.target = "Holiday_#?.jpg"
            if case .success(let preview) = p.renamePreview {
                #expect(preview.items.map(\.newName) == ["Holiday_1.jpg", "Holiday_2.jpg", nil])
            } else { Issue.record("no preview") }
            #expect(p.canAnswer)
            return p.answer(for: 0)
        }
        await eventually { h.leftPane.selection == ["Holiday_1.jpg", "Holiday_2.jpg"] }
        #expect(h.scratch.read("left/Holiday_1.jpg") == "1" && h.scratch.read("left/Holiday_2.jpg") == "2")
        #expect(!h.scratch.exists("left/IMG_1.jpg") && h.scratch.exists("left/notes.txt"))
        #expect(h.model.workspace.status == "RENAME: 2 done")

        // A chain: "a" becomes "ax" while "ax" becomes "axx".
        h.scratch.file("left/a", "A")
        h.scratch.file("left/ax", "AX")
        await h.select(["a", "ax"])
        h.model.runFunction(.rename)
        await answer(h.model) { p in
            p.text = "a#?"; p.target = "a#?x"
            return p.answer(for: 0)
        }
        await eventually { h.leftPane.selection == ["ax", "axx"] }
        #expect(h.scratch.read("left/ax") == "A" && h.scratch.read("left/axx") == "AX")

        // A clash with an entry that is not renamed: refused, nothing changes.
        h.scratch.file("left/x.jpeg"); h.scratch.file("left/y.jpeg"); h.scratch.file("left/.x.jpg")
        h.scratch.file("left/x.jpg")
        await h.select(["x.jpeg", "y.jpeg"])
        h.model.runFunction(.rename)
        await answer(h.model) { p in
            p.text = "*.jpeg"; p.target = "*.jpg"
            #expect(!p.canAnswer)
            return .pattern(source: p.text, target: p.target)
        }
        await eventually { h.model.workspace.status == "x.jpg: already exists" }
        #expect(h.scratch.exists("left/x.jpeg") && h.scratch.exists("left/y.jpeg") && !h.scratch.exists("left/y.jpg"))

        // An invalid pattern pair, then Cancel.
        h.model.runFunction(.rename)
        await answer(h.model) { p in
            p.text = "*.jpeg"; p.target = "*-*.jpg"
            #expect(!p.canAnswer)
            if case .failure = p.renamePreview {} else { Issue.record("expected an error") }
            return .cancel
        }
        #expect(h.scratch.exists("left/x.jpeg"))
    }

    @Test func makeDirectoryAndLoadIt() async {
        let h = await Harness()
        h.model.runFunction(.makedir)
        await answer(h.model, title: "New Directory") { _ in .text("made") }
        await eventually { h.leftPane.selection == ["made"] }
        h.model.runFunction(.mdload)
        await answer(h.model) { _ in .text("loaded") }
        await eventually { h.leftPane.url?.lastPathComponent == "loaded" }
        await h.model.load(.left, h.left)
        // A watcher refresh can overtake that load; wait until the pane is back.
        await eventually { same(h.leftPane.url, h.left) }
        h.model.runFunction(.makedir)
        await answer(h.model) { _ in .text("made") }   // exists
        await eventually { h.model.workspace.status == "made already exists" }
        h.model.runFunction(.makedir)
        await answer(h.model) { _ in .cancel }
    }

    @Test func duplicate() async {
        let h = await Harness()
        h.scratch.file("left/doc.txt", "D")
        await h.select(["doc.txt"])
        h.model.runFunction(.dup)
        await settle(h.model)
        await eventually { h.scratch.exists("left/doc copy.txt") }
    }

    @Test func touchCreatesOrUpdates() async throws {
        let h = await Harness()
        h.model.runFunction(.touch)
        await answer(h.model, title: "Touch") { _ in .text("new.txt") }
        await eventually { h.leftPane.selection == ["new.txt"] }
        #expect(h.scratch.exists("left/new.txt"))

        let old = h.scratch.file("left/old.txt", date: Date(timeIntervalSince1970: 1_000_000))
        await h.select(["old.txt"])
        h.model.runFunction(.touch)
        await eventually {
            ((try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
                > Date(timeIntervalSinceNow: -60)
        }
        h.leftPane.selection = []
        h.model.runFunction(.touch)
        await answer(h.model) { _ in .cancel }
    }

    @Test func setDate() async throws {
        let h = await Harness()
        let f = h.scratch.file("left/d.txt")
        await h.select(["d.txt"])
        let when = Date(timeIntervalSince1970: 1_500_000_000)
        h.model.runFunction(.setdate)
        await answer(h.model, title: "Set Date") { _ in .date(when) }
        await eventually {
            (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate == when
        }
        h.model.runFunction(.setdate)
        await answer(h.model) { _ in .cancel }
    }

    @Test func completionNotifiesWhenInTheBackground() async {
        let h = await Harness()
        h.spy.appActive = false
        for (mode, expected) in [(CompletedMode.flash, NSApplication.RequestUserAttentionType.informationalRequest),
                                 (.popup, .criticalRequest)] {
            var c = h.model.config
            c.general.completed = mode
            h.model.useConfig(c)
            h.model.notifyCompleted()
            #expect(h.spy.attention.last == expected)
        }
        var c = h.model.config
        c.general.completed = .quiet
        h.model.useConfig(c)
        let n = h.spy.attention.count
        h.model.notifyCompleted()
        h.spy.appActive = true
        c.general.completed = .popup
        h.model.useConfig(c)
        h.model.notifyCompleted()
        #expect(h.spy.attention.count == n)
    }

    @Test func operationsRunOneAfterAnotherAndCanBeCancelled() async {
        let h = await Harness()
        var order: [Int] = []
        h.model.runOperation("ONE", reload: []) { _ in
            try? await Task.sleep(for: .milliseconds(100)); order.append(1); return FileOpResult()
        }
        h.model.runOperation("TWO", reload: []) { _ in order.append(2); return FileOpResult() }
        await settle(h.model)
        #expect(order == [1, 2])

        h.model.runOperation("SLOW", reload: []) { _ in
            var r = FileOpResult()
            for _ in 0..<200 { if Task.isCancelled { r.cancelled = true; break }; try? await Task.sleep(for: .milliseconds(10)) }
            return r
        }
        await eventually { !h.model.operations.isEmpty }
        h.model.operations.first?.inBackground = true
        h.model.operations.first?.cancel()
        await settle(h.model)
        #expect(h.model.workspace.status == "SLOW: 0 done, cancelled")
    }
}
