import Foundation
import Testing
import ROCore
@testable import RO

@MainActor
struct NavigationTests {
    @Test func parentAndGo() async {
        let h = await Harness()
        let sub = h.scratch.dir("left/sub")
        h.model.go(.left, to: sub)
        await eventually { same(h.leftPane.url, sub) }
        h.model.parent(.left)
        await eventually { same(h.leftPane.url, h.left) }
    }

    @Test func rootLoadsTheVolumeRoot() async {
        let h = await Harness()
        h.model.root(.left)
        await eventually { h.leftPane.url?.path == "/" || h.leftPane.url?.pathComponents.count == 3 }
    }

    @Test func reloadAndReloadBothPickUpNewFiles() async {
        let h = await Harness()
        h.scratch.file("left/new.txt")
        h.scratch.file("right/other.txt")
        h.model.reloadBoth()
        await eventually { h.leftPane.entry(named: "new.txt") != nil && h.rightPane.entry(named: "other.txt") != nil }
    }

    @Test func enterPathResolvesRelativeAndCompletes() async {
        let h = await Harness()
        h.scratch.dir("left/Documents")
        #expect(h.model.enterPath(.left, "Doc"))
        await eventually { h.leftPane.url?.lastPathComponent == "Documents" }
        #expect(h.model.enterPath(.left, ".."))
        await eventually { same(h.leftPane.url, h.left) }
        #expect(!h.model.enterPath(.left, "/no/such/place/here"))
        #expect(h.model.workspace.status.hasPrefix("Directory not found"))
    }

    @Test func driveButtonsNormalAndActiveMode() async {
        let h = await Harness()
        let d = h.scratch.dir("drive")
        h.model.drive(Drive(label: "D", path: d.path), under: .right)
        await eventually { same(h.rightPane.url, d) }
        #expect(h.model.workspace.activeSide == .right)

        var c = h.model.config
        c.general.driveButtons = .active
        h.model.useConfig(c)
        h.model.activate(.left)
        h.model.drive(Drive(label: "D", path: d.path), under: .right)
        await eventually { same(h.leftPane.url, d) }

        h.model.drive(Drive(label: "X", path: "/no/such/drive"), under: .left)
        #expect(h.model.workspace.status.hasPrefix("Directory not found"))
    }

    @Test func openEntersFoldersAndRunsFileActions() async {
        let h = await Harness()
        h.scratch.dir("left/folder")
        h.scratch.file("left/readme.txt", "hello")
        await h.refresh()
        h.model.open(.left, h.leftPane.entry(named: "folder")!)
        await eventually { h.leftPane.url?.lastPathComponent == "folder" }

        await h.model.load(.left, h.left)
        await eventually { same(h.leftPane.url, h.left) }
        h.model.open(.left, h.leftPane.entry(named: "readme.txt")!)
        await eventually("text action") { h.scratch.exists("right/opened-text") }
    }

    @Test func openEntersPackagesOnlyWhenAsked() async {
        let h = await Harness()
        h.scratch.file("left/Thing.app/Contents/Info.plist", "<plist/>")
        await h.refresh()
        let pkg = h.leftPane.entry(named: "Thing.app")!
        #expect(pkg.isPackage)
        h.model.open(.left, pkg)
        #expect(h.spy.opened.map(\.lastPathComponent) == ["Thing.app"])
        h.model.open(.left, pkg, enterPackages: true)
        await eventually { h.leftPane.url?.lastPathComponent == "Thing.app" }
    }

    @Test func toggleHiddenAffectsBothPanes() async {
        let h = await Harness()
        h.scratch.file("left/.secret")
        await h.refresh()
        #expect(h.leftPane.entry(named: ".secret") == nil)
        h.model.toggleHidden()
        #expect(h.leftPane.showHidden && h.rightPane.showHidden)
        await eventually { h.leftPane.entry(named: ".secret") != nil }
    }

    @Test func switchActive() async {
        let h = await Harness()
        h.model.switchActive()
        #expect(h.model.workspace.activeSide == .right)
        h.model.switchActive()
        #expect(h.model.workspace.activeSide == .left)
    }

    @Test func hotDirsByModeAndMissing() async {
        let s = Scratch()
        var c = ROConfig.defaults
        let dirs = (0..<7).map { s.dir("hot\($0)") }
        c.hotDirs = dirs.map(\.path)
        c.general.hotDirs = .normal
        let h = await Harness(config: c)
        h.model.hotDir(1)
        await eventually { same(h.leftPane.url, dirs[1]) }
        h.model.hotDir(6)
        await eventually { same(h.rightPane.url, dirs[6]) }
        #expect(h.model.workspace.activeSide == .right)

        var a = c
        a.general.hotDirs = .active
        h.model.useConfig(a)
        h.model.activate(.left)
        h.model.hotDir(6)
        await eventually { same(h.leftPane.url, dirs[6]) }

        h.model.hotDir(9)
        #expect(h.model.workspace.status == "Hot dir 10 is not set")
    }

    @Test func currentGoesBack() async {
        let h = await Harness()
        let fresh = AppModel(configURL: h.scratch.url.appendingPathComponent("c2/config.json"),
                             loadStartDirectories: false, system: h.spy.actions)
        fresh.runFunction(.current)
        #expect(fresh.workspace.status == "No previous directory")

        let sub = h.scratch.dir("left/sub")
        await h.model.load(.left, sub)
        h.model.runFunction(.current)
        await eventually { same(h.leftPane.url, h.left) }
    }

    @Test func openExternalLoadsFoldersAndActsOnFiles() async {
        let h = await Harness()
        let folder = h.scratch.dir("dropped")
        let file = h.scratch.file("note.txt", "x")
        h.model.openExternal([folder, file])
        await eventually { same(h.leftPane.url, folder) }
        await eventually("file action") { h.scratch.exists("right/opened-text") }
        #expect(h.spy.activations == 1)
    }

    @Test func focusAndRegisterDoNotCrashWithoutWindows() async {
        let h = await Harness()
        let table = ROTableView()
        h.model.register(table, for: .left)
        h.model.focusActivePane()
        try? await Task.sleep(for: .milliseconds(20))
    }
}
