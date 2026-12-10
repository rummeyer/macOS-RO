import Foundation
import Testing
import ROCore
@testable import RO

@MainActor
struct CommandTests {
    @Test func perFileCommandRunsOncePerEntryAndDeselects() async {
        let h = await Harness()
        h.scratch.file("left/a b.txt", "1")
        h.scratch.file("left/c.txt", "2")
        await h.select(["a b.txt", "c.txt"])
        h.model.run(.command("cp %f %t"))
        await eventually { h.model.workspace.status == "Done: 2 commands" }
        #expect(h.model.workspace.status == "Done: 2 commands", "output: \(h.model.output.text)")
        #expect(h.scratch.exists("right/a b.txt") && h.scratch.exists("right/c.txt"))
        #expect(h.leftPane.selection.isEmpty)
        #expect(h.model.output.text.contains("$ cp"))
    }

    @Test func keepSelectionAndReloadFlags() async {
        let h = await Harness()
        h.scratch.file("left/k")
        await h.select(["k"])
        h.model.runCommand("cp %f %t &d &R &r")
        await eventually { h.rightPane.entry(named: "k") != nil }
        #expect(h.leftPane.selection == ["k"])
    }

    @Test func onceCommandAsksOnceAndRunsInTheTarget() async {
        let h = await Harness()
        h.model.runCommand("touch %R &C")
        await answer(h.model, title: "Command") { _ in .text("made-here") }
        await eventually { h.model.workspace.status.hasPrefix("Done: touch") }
        #expect(h.scratch.exists("right/made-here"))
    }

    @Test func perFileQuestion() async {
        let h = await Harness()
        h.scratch.file("left/src")
        await h.select(["src"])
        h.model.runCommand("cp %f %t/%r")
        let p = await answer(h.model) { _ in .text("renamed") }
        #expect(p?.message.contains("for src") == true)
        await eventually { h.scratch.exists("right/renamed") && h.leftPane.selection.isEmpty }

        h.leftPane.selection = ["src"]
        h.model.runCommand("cp %f %t/%r")
        await answer(h.model) { _ in .cancel }
        h.model.runCommand("echo %R")
        await answer(h.model) { _ in .cancel }
    }

    @Test func failuresStopUnlessToldNotTo() async {
        let h = await Harness()
        h.scratch.file("left/1")
        h.scratch.file("left/2")
        await h.select(["1", "2"])
        h.model.runCommand("false %f; echo boom")
        await eventually { h.model.workspace.status.hasPrefix("Done") }
        #expect(h.leftPane.selection.isEmpty)   // processed entries are deselected
        h.leftPane.selection = ["1", "2"]
        h.model.runCommand("sh -c 'echo oops; exit 3' %f")
        await eventually { h.model.workspace.status.hasPrefix("Command failed") }
        #expect(h.model.workspace.status == "Command failed (exit 3): oops")
        #expect(h.model.output.text.contains("[exit 3]"))
        #expect(h.leftPane.selection == ["1", "2"])

        h.model.output.clear()
        h.model.runCommand("sh -c 'exit 4' %f &b")
        await eventually { h.model.output.text.components(separatedBy: "[exit 4]").count == 3 }
    }

    @Test func outputModes() async {
        var c = ROConfig.defaults
        c.general.output = .off
        let h = await Harness(config: c)
        h.model.runCommand("echo quiet")
        await eventually { h.model.workspace.status.hasPrefix("Done") }
        // "off" only keeps the window closed; the log still collects output.
        #expect(!h.model.output.text.contains("$ echo quiet"))
        h.model.runCommand("echo loud &w")
        await eventually { h.model.output.text.contains("loud") }

        var on = c
        on.general.output = .on
        h.model.useConfig(on)
        h.model.runCommand("echo always")
        await eventually { h.model.output.text.contains("always") }
    }

    @Test func nothingSelectedForPerFileCommands() async {
        let h = await Harness()
        h.model.runCommand("cat %f")
        #expect(h.model.workspace.status == "Nothing selected")
    }

    @Test func actionUsesFiletypes() async {
        var c = ROConfig.defaults
        c.fileTypes.custom = [CustomType(pattern: "*.mod", name: "Module", action: "touch %t/played")]
        c.fileTypes.text = "touch %t/text"
        c.fileTypes.binary = "touch %t/binary"
        c.fileTypes.default = "touch %t/empty"
        let h = await Harness(config: c)
        h.scratch.file("left/song.mod", "M.K.")
        h.scratch.file("left/notes.txt", "hello")
        h.scratch.file("left/blob.bin", "\u{0}\u{1}\u{2}")
        h.scratch.file("left/empty", "")
        h.scratch.dir("left/folder")
        await h.refresh()
        h.leftPane.selectAll()
        h.model.runFunction(.action)
        await eventually("all four actions") {
            ["played", "text", "binary", "empty"].allSatisfy { h.scratch.exists("right/\($0)") }
        }
    }

    @Test func archivesListAndExtract() async throws {
        let h = await Harness()
        h.scratch.file("src/inside.txt", "zip me")
        let zip = h.left.appendingPathComponent("pack.zip")
        let r = await CommandRunner.run("cd \(CommandTemplate.quote(h.scratch.url.path)) && zip -qr \(CommandTemplate.quote(zip.path)) src", in: nil)
        try #require(r.succeeded)
        h.scratch.file("left/plain.txt")
        await h.select(["pack.zip"])
        h.model.runFunction(.listarc)
        await eventually { h.model.output.text.contains("inside.txt") }
        await eventually { h.leftPane.selection.isEmpty }
        h.leftPane.selection = ["pack.zip"]
        h.model.runFunction(.unarc)
        await eventually { h.scratch.exists("right/src/inside.txt") }

        await h.select(["plain.txt"])
        h.model.runFunction(.unarc)
        #expect(h.model.workspace.status == "Not an archive: plain.txt")
    }

    @Test func outputLogIsBounded() {
        let log = OutputLog()
        log.append(String(repeating: "x", count: 400_001))
        #expect(log.text.count == 300_000)
        log.clear()
        #expect(log.text.isEmpty)
    }
}
