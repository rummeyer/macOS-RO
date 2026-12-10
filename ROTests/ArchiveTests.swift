import AppKit
import Testing
import ROCore
@testable import RO

/// Archives shown as folders: entering, copying out, viewing, refusing changes.
@MainActor
struct ArchiveBrowsingTests {
    /// A harness with `left/t.zip` (a.txt, docs/readme.md, docs/deep/x.txt).
    func harness(config: ROConfig? = nil) async throws -> Harness {
        let h = await Harness(config: config)
        h.scratch.file("src/a.txt", "A")
        h.scratch.file("src/docs/readme.md", "README")
        h.scratch.file("src/docs/deep/x.txt", "X")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.arguments = ["-qr", h.left.appendingPathComponent("t.zip").path, "a.txt", "docs"]
        p.currentDirectoryURL = h.scratch.url.appendingPathComponent("src")
        p.standardInput = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
        await h.refresh()
        return h
    }

    func enter(_ h: Harness) async throws {
        let zip = try #require(h.leftPane.entry(named: "t.zip"))
        h.model.open(.left, zip)
        await eventually("the archive") { h.leftPane.isInArchive }
    }

    @Test func enterGoIntoAFolderCopyOutAndLeave() async throws {
        let h = try await harness()
        try await enter(h)
        #expect(h.leftPane.entries.map(\.name) == ["docs", "a.txt"])
        #expect(h.leftPane.infoText == "t.zip  5 items, read-only")
        #expect(h.leftPane.displayPath.hasSuffix("/left/t.zip/"))

        h.leftPane.selection = ["docs"]
        #expect(h.model.handleKey(key(KeyCode.returnKey, "\r"), side: .left))
        await eventually("docs") { h.leftPane.archive?.inner == "docs" }
        #expect(h.leftPane.entries.map(\.name) == ["deep", "readme.md"])

        // COPY a file and a folder into the real pane.
        h.leftPane.selection = ["readme.md", "deep"]
        h.model.runFunction(.copy)
        await settle(h.model)
        #expect(h.scratch.read("right/readme.md") == "README")
        #expect(h.scratch.read("right/deep/x.txt") == "X")
        #expect(h.model.workspace.status == "COPY: 2 done")
        #expect(h.leftPane.selection.isEmpty)

        // ⌫ goes up, and out of the archive at its root.
        #expect(h.model.handleKey(key(KeyCode.delete, "\u{7f}"), side: .left))
        await eventually("archive root") { h.leftPane.archive?.inner == "" }
        #expect(h.leftPane.selection == ["docs"])
        #expect(h.model.handleKey(key(KeyCode.delete, "\u{7f}"), side: .left))
        await eventually("left directory") { !h.leftPane.isInArchive }
        #expect(same(h.leftPane.url, h.left))
        #expect(h.leftPane.selection == ["t.zip"])
    }

    @Test func copyAsAndOverwriteRules() async throws {
        let h = try await harness()
        h.scratch.file("right/a.txt", "old")
        try await enter(h)
        h.leftPane.selection = ["a.txt"]
        h.model.runFunction(.copy)
        await answer(h.model, title: "Replace") { _ in .button(1) } // Skip
        await settle(h.model)
        #expect(h.scratch.read("right/a.txt") == "old")

        h.leftPane.selection = ["a.txt"]
        h.model.runFunction(.copyas)
        await answer(h.model, title: "Copy As") { _ in .text("b.txt") }
        await settle(h.model)
        #expect(h.scratch.read("right/b.txt") == "A")
    }

    @Test func changesAreRefused() async throws {
        let h = try await harness()
        try await enter(h)
        h.leftPane.selection = ["a.txt"]
        for f: ROFunction in [.delete, .move, .moveas, .rename, .makedir, .mdload, .dup, .touch, .setdate, .protect, .tags] {
            h.model.workspace.status = ""
            h.model.runFunction(f)
            #expect(h.model.workspace.status == "Archives are read-only", "\(f)")
            #expect(h.model.prompts.isEmpty, "\(f)")
        }
        // ⌘⌫ too.
        h.model.workspace.status = ""
        #expect(h.model.handleKey(key(KeyCode.delete, "\u{7f}", .command), side: .left))
        #expect(h.model.workspace.status == "Archives are read-only")
        try? await Task.sleep(for: .milliseconds(100))
        #expect(h.model.operations.isEmpty)
        #expect(h.trash.items.isEmpty)

        // Nothing is copied into an archive either.
        h.scratch.file("right/new.txt", "N")
        await h.model.load(.right, h.right)
        h.model.activate(.right)
        h.rightPane.selection = ["new.txt"]
        h.model.workspace.status = ""
        h.model.runFunction(.copy)
        #expect(h.model.workspace.status == "Archives are read-only")
        h.model.transfer([h.right.appendingPathComponent("new.txt")], to: h.leftPane.url!, move: false)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(h.model.operations.isEmpty)
        #expect(h.scratch.exists("right/new.txt"))
    }

    @Test func viewingExtractsFirst() async throws {
        let h = try await harness()
        try await enter(h)
        h.leftPane.selection = ["a.txt"]
        h.model.runFunction(.quicklook)
        await eventually("Quick Look") { !h.spy.quickLooked.isEmpty }
        let url = try #require(h.spy.quickLooked.last?.first)
        #expect(url.lastPathComponent == "a.txt")
        #expect(try String(contentsOf: url, encoding: .utf8) == "A")
        #expect(!ArchiveReader.isInsideArchive(url))

        // Double-click on a file inside runs its filetype action on the extracted copy.
        h.model.open(.left, try #require(h.leftPane.entry(named: "a.txt")))
        await eventually("text action") { h.scratch.exists("right/opened-text") }
    }

    @Test func bytesAndInfoUseTheListing() async throws {
        let h = try await harness()
        try await enter(h)
        h.leftPane.selection = ["docs", "a.txt"]
        h.model.runFunction(.bytes)
        await eventually("BYTES") { h.model.workspace.status.hasPrefix("3 files, 2 dirs") }
        h.leftPane.selection = ["a.txt"]
        h.model.runFunction(.info)
        let p = await answer(h.model, title: "a.txt") { _ in .button(0) }
        #expect(p?.message.contains("t.zip") == true)
    }

    @Test func archivesCanRunTheirActionInstead() async throws {
        var c = ROConfig.defaults
        c.fileTypes.text = "touch %t/opened-text"
        c.fileTypes.binary = "touch %t/opened-binary"
        c.fileTypes.default = "touch %t/opened-default"
        c.fileTypes.custom = []
        c.general.enterArchives = false
        let h = try await harness(config: c)
        let zip = try #require(h.leftPane.entry(named: "t.zip"))
        h.model.open(.left, zip)
        await eventually("filetype action") { h.scratch.exists("right/opened-binary") || h.scratch.exists("right/opened-default") }
        #expect(!h.leftPane.isInArchive)
        // ⌥ still enters.
        h.model.open(.left, zip, enterPackages: true)
        await eventually("the archive") { h.leftPane.isInArchive }
    }

    @Test func pathFieldEntersArchives() async throws {
        let h = try await harness()
        #expect(h.model.enterPath(.left, h.left.path + "/t.zip/docs/"))
        await eventually("docs") { h.leftPane.archive?.inner == "docs" }
        h.model.enterPath(.left, h.left.path + "/t.zip/nothing")
        await eventually("an error") { h.model.workspace.status.contains("not a directory") }
        #expect(h.leftPane.archive?.inner == "docs")
    }
}
