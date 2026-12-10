import Foundation
import Testing
@testable import ROCore

@Suite struct PatternTests {
    @Test(arguments: [
        ("*.zip", "a.zip", true), ("*.zip", "A.ZIP", true), ("*.zip", "a.zipx", false),
        ("*.{jpg,png}", "x.png", true), ("*.{jpg,png}", "x.gif", false),
        ("[a-c]*", "beta", true), ("[!a-c]*", "beta", false), ("file?.txt", "file1.txt", true),
        ("#?.info", "Disk.info", true), ("#?.info", "Disk.inf", false),
        ("(a|b)#?", "apple", true), ("(a|b)#?", "cherry", false),
        ("~(#?.bak)", "x.bak", false), ("~(#?.bak)", "x.txt", true),
        ("x#ay", "xaaay", true), ("x#ay", "xby", false),
        ("Copy (1).txt", "Copy (1).txt", true), ("Copy (1).txt", "Copy 1.txt", false),
        ("*", "anything", true), ("#?", "", true), ("*.tar.gz", "x.tar.gz", true),
        ("a+b.txt", "a+b.txt", true), ("a.b", "axb", false),
    ])
    func matches(pattern: String, name: String, expected: Bool) {
        #expect(Pattern(pattern).matches(name) == expected, "\(pattern) vs \(name)")
    }
}

@Suite struct MagicTests {
    @Test func asciiAndHex() {
        #expect(Magic("GIF8?a")!.matches(Data("GIF89a....".utf8)))
        #expect(!Magic("GIF8?a")!.matches(Data("GIF8".utf8)))
        #expect(Magic("$424D")!.matches(Data([0x42, 0x4D, 0, 0])))
        #expect(Magic("$????2D6C68??2D")!.matches(Data([1, 2, 0x2D, 0x6C, 0x68, 9, 0x2D])))
        #expect(!Magic("$????2D6C68??2D")!.matches(Data([1, 2, 0x2D, 0x6C, 0x69, 9, 0x2D])))
        #expect(Magic("") == nil)
        #expect(Magic("$4") == nil)
        #expect(Magic("$ZZ") == nil)
    }
}

@Suite struct FileTypeTests {
    @Test func matchOrder() throws {
        let t = try TempDir()
        var ft = FileTypes()
        ft.text = "TEXT %f"; ft.binary = "BIN %f"; ft.default = "DEF %f"
        ft.custom = [
            CustomType(pattern: "*", magic: "%PDF", name: "PDF", action: "PDF %f"),
            CustomType(pattern: "*.md", magic: "", name: "Markdown", action: "MD %f"),
        ]
        let m = FileTypeMatcher(fileTypes: ft, archives: [
            ArchiveType(pattern: "*.zip", name: "ZIP", list: "unzip -l %f", extract: "x"),
            ArchiveType(pattern: "*", magic: "$1F8B", name: "gzip", list: "gl", extract: "gx"),
        ])
        #expect(m.match(try t.file("a.bin", "%PDF-1.7")).name == "PDF")
        #expect(m.match(try t.file("readme.md", "# hi")).name == "Markdown")
        #expect(m.match(try t.file("notes.txt", "hällo wörld")).command == "TEXT %f")
        let bin = t.url.appendingPathComponent("x.dat")
        try Data([0, 1, 2, 255]).write(to: bin)
        #expect(m.match(bin).command == "BIN %f")
        #expect(m.match(try t.file("empty")).command == "DEF %f")
        #expect(m.match(t.url.appendingPathComponent("missing")).command == "DEF %f")
        #expect(m.archive(try t.file("a.ZIP", "PK"))?.name == "ZIP")
        let gz = t.url.appendingPathComponent("data.blob")
        try Data([0x1F, 0x8B, 8]).write(to: gz)
        #expect(m.archive(gz)?.name == "gzip")
        #expect(m.archive(try t.file("plain.txt", "x")) == nil)
    }

    @Test func utf8CutAtHeaderEnd() {
        var d = Data(repeating: 0x41, count: 511)
        d.append(0xC3) // first byte of "ä"
        #expect(FileTypeMatcher.isText(d))
        #expect(!FileTypeMatcher.isText(Data([0x41, 0x00])))
    }
}

@Suite struct CommandTemplateTests {
    let ctx = CommandContext(source: URL(fileURLWithPath: "/src dir"), target: URL(fileURLWithPath: "/dst"),
                             sourceVolume: URL(fileURLWithPath: "/"), targetVolume: URL(fileURLWithPath: "/Volumes/USB"))

    @Test func placeholders() {
        let file = URL(fileURLWithPath: "/src dir/a b.txt")
        let t = CommandTemplate("x %f %F %n %N %p %P %t %T %s %S %d %D %a")
        #expect(t.expand(ctx, file: file) ==
                "x '/src dir/a b.txt' /src dir/a b.txt 'a b.txt' a b.txt '/src dir' /src dir '/dst' /dst '/' / '/Volumes/USB' /Volumes/USB RO")
        #expect(t.isPerFile)
    }

    @Test func flagsAndEscapes() {
        let t = CommandTemplate("zip -r %R %n &c &r")
        #expect(t.flags == [.cdSource, .reloadSource])
        #expect(t.asksOnce && !t.asksPerFile && t.isPerFile)
        #expect(t.expand(ctx, file: URL(fileURLWithPath: "/src dir/f"), once: "out.zip") == "zip -r out.zip 'f'")
        let e = CommandTemplate("echo 100%% && done &b&w")
        #expect(e.expand(ctx) == "echo 100% & done")
        #expect(e.flags == [.noBreak, .waitOutput])
        #expect(!e.isPerFile)
        #expect(CommandTemplate("date +%Y").expand(ctx) == "date +%Y")
        #expect(CommandTemplate("x &C").workingDirectory(ctx)?.path == "/dst")
        #expect(CommandTemplate("x").workingDirectory(ctx)?.path == "/src dir")
        #expect(CommandTemplate("%r").asksPerFile)
        #expect(CommandTemplate("a & b").expand(ctx) == "a & b")
    }

    @Test func quotingIsShellSafe() async throws {
        let t = try TempDir()
        let names = ["plain", "with space", "it's", "$(touch pwned)", "back`tick`", "new\nline", "semi;colon", "dq\"x", "*"]
        for n in names {
            let f = try t.file(n, n)
            let cmd = CommandTemplate("cat %f").expand(CommandContext(source: t.url, target: nil), file: f)
            let r = await CommandRunner.run(cmd, in: t.url, login: false)
            #expect(r.succeeded, "\(n): \(r.output)")
            #expect(r.output == n, "\(n)")
        }
        #expect(!t.exists("pwned"))
    }

    @Test func runnerStatusOutputAndCwd() async throws {
        let t = try TempDir()
        let r = await CommandRunner.run("pwd; echo err >&2; exit 3", in: t.url, login: false)
        #expect(r.status == 3)
        #expect(r.output.contains(t.url.path))
        #expect(r.output.contains("err"))
    }

    @Test func runnerCancel() async {
        let task = Task { await CommandRunner.run("sleep 10", in: nil, login: false) }
        try? await Task.sleep(for: .milliseconds(200))
        task.cancel()
        let r = await task.value
        #expect(!r.succeeded)
    }
}

@Suite struct CommandDetailTests {
    @Test func emptyContextExpandsToEmptyStrings() {
        let ctx = CommandContext(source: nil, target: nil)
        #expect(ctx.sourceVolume == nil && ctx.targetVolume == nil)
        let t = CommandTemplate("x %f %F %n %N %p %P %t %T %s %S %d %D %r %R.")
        let expected = ["x", "''", "", "''", "", "''", "", "''", "", "''", "", "''", "", "", ""].joined(separator: " ") + "."
        #expect(t.expand(ctx) == expected)
    }

    @Test func volumesAreLookedUp() throws {
        let t = try TempDir()
        let ctx = CommandContext(source: t.url, target: t.url)
        #expect(ctx.sourceVolume != nil && ctx.sourceVolume == ctx.targetVolume)
    }

    @Test func remainingFlagsAndPerFileText() {
        let t = CommandTemplate("echo %r &d&R")
        #expect(t.flags == [.keepSelection, .reloadTarget])
        #expect(t.isPerFile && t.asksPerFile)
        let ctx = CommandContext(source: nil, target: nil)
        #expect(t.expand(ctx, perFile: "hi") == "echo hi")
        #expect(t.expand(ctx) == "echo ")
    }

    @Test func runnerFailsToLaunch() async throws {
        let t = try TempDir()
        let r = await CommandRunner.run("true", in: t.url.appendingPathComponent("missing"), login: false)
        #expect(r.status == -1 && r.output.hasPrefix("Cannot run /bin/zsh"))
    }

    @Test func outputAfterTheShellExited() async {
        // A background child keeps the pipe open after the shell is gone;
        // its output arrives in the final drain.
        let r = await CommandRunner.run("(sleep 0.3; printf late) &", in: nil, login: false)
        #expect(r.succeeded && r.output == "late")
    }

    @Test func backgroundServerDoesNotKeepTheCommandRunning() async {
        let start = Date()
        let r = await CommandRunner.run("printf started; sleep 30 &", in: nil, login: false)
        #expect(r.succeeded && r.output == "started")
        #expect(Date().timeIntervalSince(start) < 10)
    }
}

@Suite struct ArchiveDefaultTests {
    /// The default extract commands, run for real: into a target with a space,
    /// keeping a file that is already there.
    @Test(arguments: [("zip", "zip -qr %A src"), ("tar.gz", "tar czf %A src"), ("tar", "tar cf %A src")])
    func extractIntoTargetWithSpaceKeepsExistingFiles(ext: String, create: String) async throws {
        let t = try TempDir()
        try t.file("src/new.txt", "new")
        try t.file("src/same.txt", "from archive")
        let archive = t.url.appendingPathComponent("a.\(ext)")
        let made = await CommandRunner.run(create.replacingOccurrences(of: "%A", with: CommandTemplate.quote(archive.path)),
                                           in: t.url, login: false)
        #expect(made.succeeded, "\(made.output)")
        let target = try t.dir("target dir")
        try t.file("target dir/src/same.txt", "mine")
        let type = try #require(FileTypeMatcher(ROConfig.defaults).archive(archive))
        let template = CommandTemplate(type.extract)
        let cmd = template.expand(CommandContext(source: t.url, target: target), file: archive)
        let r = await CommandRunner.run(cmd, in: t.url, login: false)
        #expect(r.succeeded, "\(cmd): \(r.output)")
        #expect(try t.read("target dir/src/new.txt") == "new")
        #expect(try t.read("target dir/src/same.txt") == "mine")
        #expect(!t.exists("dir"))
    }

    @Test func oldDefaultsAreMigrated() throws {
        let json = #"{"archiveTypes": [{"pattern": "*.zip", "name": "Z", "list": "unzip -l %f", "extract": "ditto -x -k %f %T &R"},"#
            + #"{"pattern": "*.x", "name": "X", "list": "x", "extract": "mytool %f %T"}]}"#
        let c = try ConfigStore.decode(Data(json.utf8))
        #expect(c.archiveTypes.map(\.extract) == ["tar xkf %f -C %t &R", "mytool %f %T"])
    }
}
