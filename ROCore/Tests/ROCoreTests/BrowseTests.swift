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
        // A change to an entry itself (another app writes to it) shows too.
        try t.file("new.txt", "grown")
        for _ in 0..<40 where pane.entries.first?.size != 5 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(pane.entries.first?.size == 5)
    }

    @Test func watcherIgnoresDeeperChanges() async throws {
        let t = try TempDir()
        let sub = try t.dir("sub")
        let box = DirectoryWatcher.Box(directory: t.url.path) {}
        #expect(box.concerns(t.url.path) && box.concerns(t.url.path + "/") && box.concerns(sub.path))
        #expect(!box.concerns(sub.appendingPathComponent("deep.txt").path))
        #expect(DirectoryWatcher.Box(directory: "/") {}.concerns("/Applications"))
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

/// A FileManager that sees names case-sensitively, like a case-sensitive volume.
final class CaseSensitiveFileManager: FileManager, @unchecked Sendable {
    override func fileExists(atPath path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)) ?? []
        return names.contains(url.lastPathComponent)
    }
}

@Suite struct PathDetailTests {
    @Test func exactMatchWinsWithCaseSensitiveNames() throws {
        let t = try TempDir()
        try t.dir("Devs")
        try t.dir("Devsdir")
        let fm = CaseSensitiveFileManager()
        #expect(PathResolver.complete(t.url.appendingPathComponent("devs"), fileManager: fm).lastPathComponent == "Devs")
    }

    @Test func expandWithoutBaseUsesHome() {
        let home = URL(fileURLWithPath: "/Users/me")
        #expect(PathResolver.expand("  ", relativeTo: nil, home: home) == home)
        #expect(PathResolver.expand("Work", relativeTo: nil, home: home).path == "/Users/me/Work")
    }

    @Test func completeEdgeCases() throws {
        let t = try TempDir()
        try t.file("only-a-file")
        // No candidates, an unreadable parent, an empty last component.
        let none = t.url.appendingPathComponent("zzz")
        #expect(PathResolver.complete(none) == none)
        let noParent = t.url.appendingPathComponent("missing/x")
        #expect(PathResolver.complete(noParent) == noParent)
        // Only a file matches the prefix: it is picked (resolve then rejects it).
        #expect(PathResolver.complete(t.url.appendingPathComponent("only")).lastPathComponent == "only-a-file")
    }
}

@Suite struct ModelDetailTests {
    @Test func volumeInfoNumbers() {
        let url = URL(fileURLWithPath: "/")
        let v = VolumeInfo(name: "Disk", url: url, total: 1000, available: 250)
        #expect(v.used == 750 && v.percentFull == 75)
        #expect(VolumeInfo(name: "X", url: url, total: 0, available: 0).percentFull == 0)
        #expect(VolumeInfo(name: "X", url: url, total: 10, available: 20).used == 0)
        #expect(Format.volume(v) == "Disk  75% full, \(Format.bytes(250)) free, \(Format.bytes(750)) in use")
        #expect(Format.volume(nil) == "No Directory")
        #expect(Format.volumeDetail(v) == "75%  \(Format.bytes(250)) free")
    }

    @Test func formatErrors() {
        let posix = NSError(domain: NSCocoaErrorDomain, code: 4,
                            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))])
        #expect(Format.error(posix) == "No such file or directory")
        let withPath = NSError(domain: NSCocoaErrorDomain, code: 4,
                               userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)),
                                          NSFilePathErrorKey: "/x"])
        #expect(Format.error(withPath) == "Permission denied (/x)")
        #expect(Format.error(NSError(domain: "x", code: 1, userInfo: [NSLocalizedDescriptionKey: "boom"])) == "boom")
        #expect(Format.selection(dirs: 2, files: 1, bytes: nil) == "2 dirs, 1 file selected")
        #expect(Format.count(1, "file", "files") == "1 file" && Format.count(0, "dir", "dirs") == "0 dirs")
        #expect(Format.path(URL(fileURLWithPath: "/Users/me"), home: URL(fileURLWithPath: "/Users/me")) == "~")
    }

    @Test func entryValues() {
        let e = Entry(url: URL(fileURLWithPath: "/x/A.TXT"), isDirectory: false, tags: ["Red", "Work"])
        #expect(e.tagText == "Red, Work")
        #expect(e.sortSize == -1 && e.sortDate == .distantPast)
        #expect(e.fileExtension == "txt" && e.id == "A.TXT")
    }

    @Test func magicLength() {
        #expect(Magic("GIF8?a")?.length == 6)
        #expect(Magic("$????2D")?.length == 3)
    }

    @Test func loaderFallbacks() throws {
        let t = try TempDir()
        // No resource values at all.
        let missing = DirectoryLoader.entry(for: t.url.appendingPathComponent(".gone"))
        #expect(!missing.isDirectory && !missing.isSymlink && missing.isHidden && missing.size == 0 && missing.tags.isEmpty)
        // A link whose target is missing.
        try FileManager.default.createSymbolicLink(atPath: t.url.appendingPathComponent("dangling").path,
                                                   withDestinationPath: "nowhere")
        let link = DirectoryLoader.entry(for: t.url.appendingPathComponent("dangling"))
        #expect(link.isSymlink && !link.isDirectory && !link.isPackage)
    }
}

@Suite struct FileTypeDetailTests {
    @Test func matcherFromConfig() throws {
        let t = try TempDir()
        var c = ROConfig.defaults
        c.fileTypes.custom = []
        c.fileTypes.text = "T"
        c.archiveTypes = [ArchiveType(pattern: "*.zip", name: "ZIP", list: "l", extract: "x")]
        let m = FileTypeMatcher(c)
        #expect(m.match(try t.file("a.txt", "hi")).command == "T")
        #expect(m.archive(try t.file("a.zip", "PK"))?.name == "ZIP")
    }

    @Test func invalidUTF8IsBinary() {
        #expect(!FileTypeMatcher.isText(Data([0x41, 0xFF, 0xFE, 0xFF, 0xFE, 0x41])))
    }

    @Test(arguments: [
        ("x#[ab]y", "xababy", true), ("x#[ab]y", "xacy", false),
        ("#?'?", "what?", true), ("#?'?", "what", false),
        ("x#'*y", "x**y", true), ("x#'*y", "xzy", false),
    ])
    func amigaClassAndEscape(pattern: String, name: String, expected: Bool) {
        #expect(Pattern(pattern).matches(name) == expected, "\(pattern) vs \(name)")
    }
}

@Suite @MainActor struct PaneDetailTests {
    @Test func rootGoesToTheVolume() async throws {
        let t = try TempDir()
        let pane = Pane(side: .left)
        try await pane.root() // nothing loaded: nothing happens
        #expect(pane.url == nil)
        try await pane.load(t.url)
        try await pane.root()
        #expect(pane.url == VolumeInfo.of(t.url)?.url.standardizedFileURL)
        // A directory that is gone has no volume: root falls back to "/".
        pane.setListing(t.url.appendingPathComponent("gone"), entries: [])
        try await pane.root()
        #expect(pane.url?.path == "/")
    }

    @Test func reloadDuringNavigationKeepsTheTarget() async throws {
        let t = try TempDir()
        let a = try t.dir("a"), b = try t.dir("b")
        try t.file("b/inside")
        let pane = Pane(side: .left)
        try await pane.load(a)
        let navigation = Task { @MainActor in try await pane.load(b) }
        // Let the navigation start (it is now waiting for its listing).
        await waitUntilLoading(pane)
        // A watcher refresh arrives while the navigation is in flight.
        try await pane.reload()
        try await navigation.value
        #expect(pane.url == b.standardizedFileURL)
        #expect(pane.entries.map(\.name) == ["inside"])
        #expect(!pane.isLoading)
    }

    @Test func supersededLoadReturnsOnceTheNewestIsDone() async throws {
        let t = try TempDir()
        let a = try t.dir("a"), b = try t.dir("b")
        let pane = Pane(side: .left)
        // Both start before either listing arrives: the main actor runs them in order,
        // and the first waits for its listing off the main actor.
        let first = Task { @MainActor in try await pane.load(a) }
        let second = Task { @MainActor in try await pane.load(b) }
        try await first.value
        // The overtaken load must not return while the pane still shows nothing.
        #expect(pane.url == b.standardizedFileURL)
        #expect(!pane.isLoading)
        try await second.value
    }

    @Test func historyAndApply() {
        let pane = Pane(side: .right, historyLimit: 3)
        let urls = (1...5).map { URL(fileURLWithPath: "/d\($0)") }
        pane.setHistory(urls)
        #expect(pane.history == Array(urls.prefix(3)))
        var settings = PaneSettings()
        settings.sort = .date; settings.order = .descending; settings.first = .mixed
        pane.apply(settings, showHidden: true, historyLimit: 0)
        #expect(pane.sort == SortSpec(key: .date, order: .descending, first: .mixed))
        #expect(pane.showHidden && pane.historyLimit == 1 && pane.history == [urls[0]])
        pane.apply(settings, showHidden: false, historyLimit: 10)
        #expect(pane.history == [urls[0]])
    }

    @Test func entryNamedAndDuplicateNamesInOther() {
        let p = Pane(side: .left)
        let e = { (n: String) in Entry(url: URL(fileURLWithPath: "/x/\(n)"), isDirectory: false, size: 1,
                                       modified: Date(timeIntervalSince1970: 100)) }
        p.setListing(URL(fileURLWithPath: "/x"), entries: [e("a"), e("b")])
        #expect(p.entry(named: "b")?.name == "b")
        #expect(p.entry(named: "c") == nil)
        // The other side lists "A" and "a" (case-sensitive volume): the first wins.
        #expect(p.selectUpdates(comparedTo: [e("A"), e("a")]) == 1)
        #expect(p.selection == ["b"])
    }
}

/// Waits (bounded) until `pane` is loading. Sleeps instead of `Task.yield()`: a
/// yielding loop on the main actor can starve the load it waits for (it hung CI).
@MainActor
func waitUntilLoading(_ pane: Pane) async {
    for _ in 0..<2000 where !pane.isLoading { try? await Task.sleep(for: .milliseconds(1)) }
}

struct AmigaDateTests {
    private let utc = TimeZone(identifier: "UTC")!
    private var date: Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = utc
        return c.date(from: DateComponents(year: 1995, month: 11, day: 24, hour: 18, minute: 56))!
    }

    @Test func listDateAndTime() {
        #expect(Format.amigaDate(date, timeZone: utc) == "24.Nov 95")
        #expect(Format.amigaTime(date, timeZone: utc) == "18:56:00")
    }

    @Test func clock() {
        #expect(Format.amigaClock(date, timeZone: utc) == "Friday 24-Nov-95 18:56")
        #expect(Format.amigaClock(date, day: false, seconds: true, timeZone: utc) == "24-Nov-95 18:56:00")
        #expect(Format.amigaClock(date, day: false, date: false, time: false, timeZone: utc) == "")
    }

    @Test func memoryDisplay() throws {
        let free = try #require(SystemMemory.available())
        #expect(free > 0 && free <= SystemMemory.total)
        #expect(SystemMemory.total > 1 << 30)
    }
}
