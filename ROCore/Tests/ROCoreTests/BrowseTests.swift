import Foundation
import Testing
@testable import ROCore

@Suite struct SortTests {
    func e(_ name: String, dir: Bool = false, size: Int64 = 0, date: TimeInterval = 0) -> Entry {
        Entry(url: URL(fileURLWithPath: "/x/\(name)"), isDirectory: dir, size: dir ? nil : size,
              modified: Date(timeIntervalSince1970: date))
    }

    @Test func dirsFirstNatural() {
        let s = SortSpec()
        let out = s.sorted([e("b10"), e("Zdir", dir: true), e("b2"), e("adir", dir: true)])
        #expect(out.map(\.name) == ["adir", "Zdir", "b2", "b10"])
    }

    @Test func filesFirstDescendingBySize() {
        let s = SortSpec(key: .size, order: .descending, first: .files)
        let out = s.sorted([e("d", dir: true), e("small", size: 1), e("big", size: 100)])
        #expect(out.map(\.name) == ["big", "small", "d"])
    }

    @Test func mixedByDateAndType() {
        let byDate = SortSpec(key: .date, first: .mixed)
        #expect(byDate.sorted([e("new", date: 9), e("d", dir: true, date: 5), e("old", date: 1)]).map(\.name)
                == ["old", "d", "new"])
        let byType = SortSpec(key: .type, first: .mixed)
        #expect(byType.sorted([e("a.txt"), e("b.jpg"), e("c")]).map(\.name) == ["c", "b.jpg", "a.txt"])
    }

    @Test func cycle() {
        #expect(SortSpec(key: .type).cycled().key == .name)
        #expect(SortSpec(key: .name).cycled().key == .size)
    }
}

@Suite struct PathResolverTests {
    @Test func expandsHomeAndRelative() {
        let home = URL(fileURLWithPath: "/Users/me")
        #expect(PathResolver.expand("~", relativeTo: nil, home: home).path == "/Users/me")
        #expect(PathResolver.expand("~/Work", relativeTo: nil, home: home).path == "/Users/me/Work")
        #expect(PathResolver.expand("sub/../other", relativeTo: URL(fileURLWithPath: "/a/b"), home: home).path == "/a/b/other")
        #expect(PathResolver.expand("/a/b/../c", relativeTo: nil, home: home).path == "/a/c")
        #expect(PathResolver.expand("", relativeTo: URL(fileURLWithPath: "/tmp"), home: home).path == "/tmp")
    }

    @Test func completesLastComponent() throws {
        let t = try TempDir()
        try t.dir("Devs/DOSDrivers")
        try t.file("Devs/DOS.txt")
        try t.dir("Devs/DataTypes")
        try t.dir("L/FileSystem_Trans")
        #expect(PathResolver.resolve("Devs/dos", relativeTo: t.url)?.lastPathComponent == "DOSDrivers")
        #expect(PathResolver.resolve("Devs/DataTypes/../../L/File", relativeTo: t.url)?.lastPathComponent == "FileSystem_Trans")
        #expect(PathResolver.resolve("Devs/nothing", relativeTo: t.url) == nil)
        #expect(PathResolver.resolve("Devs/DOS.txt", relativeTo: t.url) == nil) // a file, not a dir
    }

    @Test func formatPath() {
        let home = URL(fileURLWithPath: "/Users/me")
        #expect(Format.path(URL(fileURLWithPath: "/Users/me/Work"), home: home) == "~/Work")
        #expect(Format.path(URL(fileURLWithPath: "/Users/meow"), home: home) == "/Users/meow")
    }
}

@Suite struct LoaderTests {
    @Test func loadsEntries() throws {
        let t = try TempDir()
        try t.file("a.txt", "hello")
        try t.file(".hidden")
        try t.dir("sub")
        try t.dir("App.app")
        try FileManager.default.createSymbolicLink(at: t.url.appendingPathComponent("link"), withDestinationURL: t.url.appendingPathComponent("sub"))
        let visible = try DirectoryLoader.load(t.url, showHidden: false)
        #expect(Set(visible.map(\.name)) == ["a.txt", "sub", "App.app", "link"])
        let all = try DirectoryLoader.load(t.url, showHidden: true)
        #expect(all.contains { $0.name == ".hidden" })
        let a = visible.first { $0.name == "a.txt" }!
        #expect(a.size == 5 && !a.isDirectory)
        #expect(visible.first { $0.name == "sub" }!.isFolder)
        let app = visible.first { $0.name == "App.app" }!
        #expect(app.isPackage && !app.isFolder)
        let link = visible.first { $0.name == "link" }!
        #expect(link.isSymlink && link.isFolder)
    }
}

@Suite @MainActor struct PaneTests {
    @Test func loadParentHistorySelection() async throws {
        let t = try TempDir()
        try t.dir("sub")
        try t.file("sub/x.txt", "1234")
        try t.file("sub/y.txt", "12")
        let pane = Pane(side: .left, historyLimit: 2)
        try await pane.load(t.url.appendingPathComponent("sub"))
        #expect(pane.entries.map(\.name) == ["x.txt", "y.txt"])
        pane.selection = ["x.txt", "y.txt"]
        #expect(pane.infoText.hasPrefix("2 files"))
        try await pane.reload()
        #expect(pane.selection.count == 2) // kept across reload
        try await pane.parent()
        #expect(pane.url == t.url.standardizedFileURL)
        #expect(pane.selection == ["sub"])
        #expect(pane.history.count == 2)
        try await pane.load(URL(fileURLWithPath: "/"))
        #expect(pane.history.count == 2) // limit
        #expect(pane.history.first?.path == "/")
    }

    @Test func failedLoadKeepsListing() async throws {
        let t = try TempDir()
        try t.file("a")
        let ws = Workspace()
        try await ws.left.load(t.url)
        await ws.perform { try await ws.left.load(t.url.appendingPathComponent("missing")) }
        #expect(ws.left.url == t.url.standardizedFileURL)
        #expect(!ws.status.isEmpty)
    }

    @Test func autoRefresh() async throws {
        let t = try TempDir()
        let pane = Pane(side: .left)
        pane.autoRefresh = true
        try await pane.load(t.url)
        #expect(pane.entries.isEmpty)
        try t.file("new.txt")
        for _ in 0..<40 where pane.entries.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(pane.entries.map(\.name) == ["new.txt"])
    }

    @Test func activeAndTarget() {
        let ws = Workspace()
        #expect(ws.active === ws.left && ws.target === ws.right)
        ws.toggleActive()
        #expect(ws.active === ws.right)
    }
}

@Suite @MainActor struct SelectionTests {
    @Test func allNoneToggle() {
        let p = Pane(side: .left)
        p.setListing(URL(fileURLWithPath: "/x"), entries: ["a", "b", "c"].map {
            Entry(url: URL(fileURLWithPath: "/x/\($0)"), isDirectory: false, size: 1)
        })
        p.selectAll()
        #expect(p.selection == ["a", "b", "c"])
        p.selection = ["a"]
        p.toggleSelection()
        #expect(p.selection == ["b", "c"])
        p.selectNone()
        #expect(p.selection.isEmpty)
    }
}
