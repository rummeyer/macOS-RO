import Foundation
import Testing
@testable import ROCore

/// Runs a tool in `dir` and waits for it (archive tools for the tests).
@discardableResult
func runTool(_ path: String, _ args: [String], in dir: URL) throws -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.currentDirectoryURL = dir
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try p.run()
    p.waitUntilExit()
    return p.terminationStatus
}

/// A source tree with awkward names, and archives of it in every format.
final class ArchiveFixture {
    let t: TempDir
    var src: URL { t.url.appendingPathComponent("src") }

    init() throws {
        t = try TempDir()
        try t.file("src/a b.txt", "hello")
        try t.file("src/docs/readme.md", "read me")
        try t.file("src/docs/deep/x [1].txt", "brackets")
        try t.file("src/with space/ä ö*.txt", "umlauts")
        try t.file("src/.hidden", "h")
        try t.dir("src/empty")
    }

    /// Creates `name` from the source tree with the tool the name asks for.
    @discardableResult
    func archive(_ name: String) throws -> URL {
        let dst = t.url.appendingPathComponent(name)
        let items = ["a b.txt", "docs", "with space", ".hidden", "empty"]
        let status: Int32
        switch name {
        case let n where n.hasSuffix(".zip"): status = try runTool("/usr/bin/zip", ["-qr", dst.path] + items, in: src)
        case let n where n.hasSuffix(".7z"): status = try runTool("/usr/bin/tar", ["--format=7zip", "-cf", dst.path] + items, in: src)
        default: status = try runTool("/usr/bin/tar", ["-caf", dst.path] + items, in: src)
        }
        #expect(status == 0)
        return dst
    }
}

@Suite struct MtreeParserTests {
    @Test func parsesTypesSizesDatesAndEscapes() {
        let text = """
        #mtree
        /. time=1.0 mode=755 type=dir
        ./a\\040b.txt time=1700000000.5 mode=644 type=file size=3
        ./link time=1.0 type=link link=a\\040b.txt
        ./docs time=1.0 type=dir
        ./with\\040space/\\303\\244.txt time=1.0 type=file size=12
        ./back\\134slash type=file size=1
        ../evil type=file size=1
        ./dev type=char
        """
        let items = MtreeParser.parse(text)
        #expect(items.map(\.path) == ["a b.txt", "link", "docs", "with space/ä.txt", "back\\slash", "dev"])
        #expect(items[0].size == 3 && items[0].kind == .file)
        #expect(items[0].modified == Date(timeIntervalSince1970: 1_700_000_000.5))
        #expect(items[1].kind == .link && items[1].linkTarget == "a b.txt")
        #expect(items[2].kind == .directory && items[2].size == nil)
        #expect(items[5].kind == .other)
    }

    @Test func normalizesPaths() {
        #expect(MtreeParser.normalize("./docs/") == "docs")
        #expect(MtreeParser.normalize("/abs/x") == "abs/x")
        #expect(MtreeParser.normalize(".") == nil)
        #expect(MtreeParser.normalize("a/../b") == nil)
    }
}

@Suite struct ArchiveTreeTests {
    let tree = ArchiveTree([
        ArchiveItem(path: "a.txt", kind: .file, size: 1),
        ArchiveItem(path: "x/y/z.txt", kind: .file, size: 10), // x and x/y are implied
        ArchiveItem(path: "x", kind: .directory),
        ArchiveItem(path: "x/b.txt", kind: .file, size: 5),
        ArchiveItem(path: "a.txt", kind: .file, size: 2), // a later entry wins
    ])

    @Test func impliedDirectoriesAndContents() {
        #expect(tree.count == 5)
        #expect(tree.isDirectory("") && tree.isDirectory("x") && tree.isDirectory("x/y"))
        #expect(!tree.isDirectory("a.txt") && !tree.isDirectory("nothing"))
        #expect(tree.contents(of: "")?.map(\.name).sorted() == ["a.txt", "x"])
        #expect(tree.contents(of: "x")?.map(\.name).sorted() == ["b.txt", "y"])
        #expect(tree.contents(of: "a.txt") == nil)
        #expect(tree.items["a.txt"]?.size == 2)
    }

    @Test func measuresRecursively() {
        let m = tree.measure(["x", "a.txt"])
        #expect(m.files == 3 && m.dirs == 2 && m.bytes == 17)
    }
}

@Suite struct ArchiveReaderTests {
    @Test func browsableNames() {
        for name in ["a.zip", "B.ZIP", "a.tar", "a.tar.gz", "a.tgz", "a.tar.bz2", "a.tbz", "a.tar.xz", "a.txz", "a.7z"] {
            #expect(ArchiveReader.isBrowsable(URL(fileURLWithPath: "/x/\(name)")), "\(name)")
        }
        for name in ["a.gz", "a.txt", "zip", ".zip", "a.dmg"] {
            #expect(!ArchiveReader.isBrowsable(URL(fileURLWithPath: "/x/\(name)")), "\(name)")
        }
    }

    @Test func recognisesArchivesByContent() throws {
        let f = try ArchiveFixture()
        func renamed(_ archive: String, _ name: String) throws -> URL {
            let dst = f.t.url.appendingPathComponent(name)
            try FileManager.default.moveItem(at: try f.archive(archive), to: dst)
            return dst
        }
        // No extension, an unknown one, or an archive type: the content decides.
        #expect(ArchiveReader.isBrowsable(try renamed("a.zip", "zipped")))
        #expect(ArchiveReader.isBrowsable(try renamed("b.7z", "comic.cbz")))
        #expect(ArchiveReader.isBrowsable(try renamed("c.tar", "backup.bak")))
        #expect(ArchiveReader.isBrowsable(try renamed("d.zip", "lib.jar")))
        // Documents that are zips inside stay documents.
        #expect(!ArchiveReader.isBrowsable(try renamed("e.zip", "letter.docx")))
        #expect(!ArchiveReader.isBrowsable(try renamed("f.zip", "book.epub")))
        // Other files without an extension are no archives.
        try f.t.file("notes", "just text")
        #expect(!ArchiveReader.isBrowsable(f.t.url.appendingPathComponent("notes")))
        // And a pane can go into one.
        let zipped = f.t.url.appendingPathComponent("zipped")
        #expect(ArchiveReader.split(zipped.appendingPathComponent("docs"))?.inner == "docs")
    }

    @Test func escapesPatterns() {
        #expect(ArchiveReader.pattern("a [1]*?.txt") == "a \\[1]\\*\\?.txt")
        #expect(ArchiveReader.pattern("back\\slash") == "back\\\\slash")
    }

    @Test func splitsPathsBelowArchives() throws {
        let f = try ArchiveFixture()
        let zip = try f.archive("t.zip")
        #expect(ArchiveReader.split(zip)?.inner == "")
        let inner = try #require(ArchiveReader.split(zip.appendingPathComponent("docs/deep")))
        #expect(inner.archive == zip.standardizedFileURL && inner.inner == "docs/deep")
        #expect(ArchiveReader.split(f.src) == nil)                                  // a directory
        #expect(ArchiveReader.split(f.src.appendingPathComponent("a b.txt/x")) == nil) // not an archive
        #expect(ArchiveReader.split(f.src.appendingPathComponent("missing/x")) == nil)
        #expect(ArchiveReader.isInsideArchive(zip.appendingPathComponent("anything")))
    }

    @Test(arguments: ["t.zip", "t.tar", "t.tar.gz", "t.tgz", "t.tar.bz2", "t.tar.xz", "t.7z"])
    func listsEveryFormat(_ name: String) throws {
        let f = try ArchiveFixture()
        let tree = try ArchiveReader.list(f.archive(name))
        #expect(tree.contents(of: "")?.map(\.name).sorted() == [".hidden", "a b.txt", "docs", "empty", "with space"])
        #expect(tree.items["a b.txt"]?.size == 5)
        #expect(tree.items["a b.txt"]?.modified != nil)
        #expect(tree.isDirectory("docs/deep") && tree.isDirectory("empty"))
        let umlaut = try #require(tree.contents(of: "with space")?.first)
        #expect(umlaut.name.precomposedStringWithCanonicalMapping == "ä ö*.txt")
    }

    @Test func listsZipWithoutDirectoryEntries() throws {
        let f = try ArchiveFixture()
        let zip = f.t.url.appendingPathComponent("nodirs.zip")
        #expect(try runTool("/usr/bin/zip", ["-qrD", zip.path, "docs", "a b.txt"], in: f.src) == 0)
        let tree = try ArchiveReader.list(zip)
        #expect(tree.isDirectory("docs") && tree.isDirectory("docs/deep"))
        #expect(tree.contents(of: "docs/deep")?.map(\.name) == ["x [1].txt"])
    }

    @Test func refusesBrokenArchives() throws {
        let t = try TempDir()
        let bad = try t.file("bad.zip", "\u{0}\u{1}not an archive")
        #expect(throws: FileOpError.self) { try ArchiveReader.list(bad) }
    }

    @Test(arguments: ["t.zip", "t.tgz"])
    func extractsFilesAndFolders(_ name: String) throws {
        let f = try ArchiveFixture()
        let archive = try f.archive(name)
        let tree = try ArchiveReader.list(archive)
        let umlaut = try #require(tree.contents(of: "with space")?.first).path
        let out = try f.t.dir("out")
        try ArchiveReader.extract(archive, paths: ["docs", "a b.txt", umlaut], to: out)
        #expect(try f.t.read("out/a b.txt") == "hello")
        #expect(try f.t.read("out/docs/deep/x [1].txt") == "brackets")
        #expect(try f.t.read("out/\(umlaut)") == "umlauts")
        #expect(!f.t.exists("out/.hidden"))
        let one = try f.t.dir("one")
        try ArchiveReader.extract(archive, paths: ["docs/deep/x [1].txt"], to: one)
        #expect(f.t.exists("one/docs/deep/x [1].txt") && !f.t.exists("one/docs/readme.md"))
        #expect(throws: FileOpError.self) { try ArchiveReader.extract(archive, paths: ["missing"], to: one) }
    }

    @Test func locatesAndReusesTheListing() throws {
        let f = try ArchiveFixture()
        let zip = try f.archive("t.zip")
        let root = try #require(try ArchiveReader.locate(zip))
        #expect(root.inner == "" && root.url == zip.standardizedFileURL)
        let docs = try #require(try ArchiveReader.locate(zip.appendingPathComponent("docs"), cached: root))
        #expect(docs.inner == "docs" && docs.tree == root.tree)
        #expect(docs.path(of: "deep") == "docs/deep")
        #expect(docs.path(of: zip.appendingPathComponent("docs/deep")) == "docs/deep")
        #expect(throws: FileOpError.self) { try ArchiveReader.locate(zip.appendingPathComponent("a b.txt")) }
        #expect(try ArchiveReader.locate(f.src) == nil)
        let hidden = ArchiveReader.entries(root, showHidden: false).map(\.name)
        #expect(!hidden.contains(".hidden") && hidden.contains("docs"))
        #expect(ArchiveReader.entries(root, showHidden: true).map(\.name).contains(".hidden"))
    }
}

@MainActor @Suite struct ArchivePaneTests {
    @Test func browsesIntoAndOutOfAnArchive() async throws {
        let f = try ArchiveFixture()
        let zip = try f.archive("t.zip")
        let pane = Pane(side: .left)
        try await pane.load(f.t.url)
        #expect(!pane.isInArchive)
        try await pane.load(zip)
        #expect(pane.isInArchive && pane.archive?.inner == "")
        #expect(pane.entries.map(\.name) == ["docs", "empty", "with space", "a b.txt"])
        #expect(pane.infoText == "t.zip  9 items, read-only")
        #expect(pane.displayPath.hasSuffix("/t.zip/"))
        #expect(pane.volume != nil)
        try await pane.load(try #require(pane.entry(named: "docs")).url)
        #expect(pane.archive?.inner == "docs")
        #expect(pane.entries.map(\.name) == ["deep", "readme.md"])
        #expect(pane.entry(named: "readme.md")?.size == 7)
        #expect(pane.realDirectory == f.t.url.standardizedFileURL)
        pane.selection = ["readme.md"]
        #expect(pane.infoText == "1 file, \(Format.bytes(7)) selected")
        try await pane.parent()
        #expect(pane.archive?.inner == "" && pane.selection == ["docs"])
        try await pane.parent()
        #expect(!pane.isInArchive && pane.url == f.t.url.standardizedFileURL && pane.selection == ["t.zip"])
        #expect(pane.history.first == f.t.url.standardizedFileURL)
        #expect(pane.history.contains(zip.appendingPathComponent("docs").standardizedFileURL))
    }

    @Test func rootGoesToTheArchiveRootFirst() async throws {
        let f = try ArchiveFixture()
        let tgz = try f.archive("t.tgz")
        let pane = Pane(side: .left)
        try await pane.load(tgz.appendingPathComponent("docs/deep"))
        #expect(pane.entries.map(\.name) == ["x [1].txt"])
        try await pane.root()
        #expect(pane.archive?.inner == "")
        try await pane.root()
        #expect(!pane.isInArchive)
    }

    @Test func missingDirectoryKeepsThePane() async throws {
        let f = try ArchiveFixture()
        let zip = try f.archive("t.zip")
        let pane = Pane(side: .left)
        try await pane.load(zip)
        await #expect(throws: FileOpError.self) { try await pane.load(zip.appendingPathComponent("nope")) }
        #expect(pane.archive?.inner == "")
    }

    @Test func pathResolverAcceptsArchivePaths() throws {
        let f = try ArchiveFixture()
        let zip = try f.archive("t.zip")
        #expect(PathResolver.resolve("t.zip/docs/", relativeTo: f.t.url) == zip.appendingPathComponent("docs").standardizedFileURL)
        #expect(PathResolver.resolve("t.zi", relativeTo: f.t.url) == zip.standardizedFileURL)
        #expect(PathResolver.resolve("src/a b.txt", relativeTo: f.t.url) == nil)
    }
}

@Suite struct ArchiveSettingsTests {
    @Test func enterArchivesDefaultsToTrueAndRoundTrips() throws {
        let old = try JSONDecoder().decode(ROConfig.self, from: Data(#"{"general": {"showHidden": true}}"#.utf8))
        #expect(old.general.enterArchives && old.general.showHidden)
        var c = ROConfig.defaults
        c.general.enterArchives = false
        let back = try JSONDecoder().decode(ROConfig.self, from: JSONEncoder().encode(c))
        #expect(!back.general.enterArchives)
    }

    @Test func appearancesDecodeAndTheOldPixelFontSwitchMapsToMagicWB() throws {
        func theme(_ json: String) throws -> ThemeName {
            try JSONDecoder().decode(ROConfig.self, from: Data(json.utf8)).general.theme
        }
        #expect(try theme(#"{"general": {"theme": "retro"}}"#) == .retro)
        #expect(try theme(#"{"general": {"theme": "retro", "pixelFont": true}}"#) == .retro)
        #expect(try theme(#"{"general": {"theme": "retro", "pixelFont": false}}"#) == .magicwb)
        #expect(try theme(#"{"general": {"theme": "modern", "pixelFont": false}}"#) == .modern)
        var c = ROConfig.defaults
        c.general.theme = .magicwb
        let data = try JSONEncoder().encode(c)
        #expect(try JSONDecoder().decode(ROConfig.self, from: data).general.theme == .magicwb)
        #expect(!String(decoding: data, as: UTF8.self).contains("pixelFont"))
    }

    @Test func functionsThatChangeTheSource() {
        let refused = ROFunction.allCases.filter(\.changesSource)
        #expect(Set(refused) == [.move, .moveas, .delete, .rename, .dup, .makedir, .mdload, .touch, .setdate, .tags, .protect])
        #expect(!ROFunction.copy.changesSource && !ROFunction.quicklook.changesSource)
    }
}
