import Foundation
import Testing
@testable import ROCore

/// Collects what an operation asked and reported.
final class Recorder: @unchecked Sendable {
    let lock = NSLock()
    var conflicts: [Conflict] = []
    var errors: [FileOpFailure] = []
    var progress: [FileOpProgress] = []
    var conflictAnswer: ConflictDecision = .skip
    var errorAnswer: ErrorDecision = .skip

    var handlers: FileOpHandlers {
        FileOpHandlers(
            progress: { p in self.lock.withLock { self.progress.append(p) } },
            conflict: { c in self.lock.withLock { self.conflicts.append(c); return self.conflictAnswer } },
            error: { e in self.lock.withLock { self.errors.append(e); return self.errorAnswer } })
    }
}

/// A fake Trash inside the test directory.
func fakeTrash(_ t: TempDir) -> @Sendable (URL) throws -> Void {
    let trashDir = t.url.appendingPathComponent(".Trash-test")
    return { url in
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url, to: trashDir.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent))
    }
}

@Suite struct FileOpsTests {
    func ops(_ t: TempDir, _ r: Recorder, overwrite: OverwritePolicy = .verify, verify: Bool = false) -> FileOperations {
        var o = FileOpOptions()
        o.overwrite = overwrite
        o.verify = verify
        return FileOperations(options: o, handlers: r.handlers, trash: fakeTrash(t))
    }

    @Test func copyTreeKeepsDatesAndTags() async throws {
        let t = try TempDir()
        let old = Date(timeIntervalSince1970: 1_000_000_000)
        try t.file("src/a.txt", "hello", modified: old)
        try t.file("src/sub/b.txt", "world")
        try FileManager.default.createSymbolicLink(atPath: t.url.appendingPathComponent("src/link").path, withDestinationPath: "a.txt")
        var u = t.url.appendingPathComponent("src/a.txt")
        var rv = URLResourceValues(); rv.tagNames = ["Red"]
        try u.setResourceValues(rv)
        try t.dir("dst")
        let r = Recorder()
        let result = await ops(t, r).copy([t.url.appendingPathComponent("src")], to: t.url.appendingPathComponent("dst"))
        #expect(result.done == 1 && result.failed == 0)
        #expect(try t.read("dst/src/a.txt") == "hello")
        #expect(try t.read("dst/src/sub/b.txt") == "world")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: t.url.appendingPathComponent("dst/src/link").path) == "a.txt")
        let attrs = try FileManager.default.attributesOfItem(atPath: t.url.appendingPathComponent("dst/src/a.txt").path)
        #expect((attrs[.modificationDate] as! Date).timeIntervalSince1970 == 1_000_000_000)
        u = t.url.appendingPathComponent("dst/src/a.txt")
        #expect(try u.resourceValues(forKeys: [.tagNamesKey]).tagNames == ["Red"])
        #expect(t.exists("src/a.txt")) // copy keeps the source
        #expect(r.progress.last?.doneBytes == r.progress.last?.totalBytes)
        #expect(r.progress.last?.fraction == 1)
        // No temporary files left behind.
        #expect(try FileManager.default.contentsOfDirectory(atPath: t.url.appendingPathComponent("dst/src").path).allSatisfy { !$0.hasPrefix(".ro-") })
    }

    @Test func copyAsAndVerify() async throws {
        let t = try TempDir()
        let src = try t.file("a.txt", "data")
        let r = Recorder()
        let result = await ops(t, r, verify: true).copy([src], to: t.url, names: [src: "b.txt"])
        #expect(result.done == 1)
        #expect(try t.read("b.txt") == "data")
    }

    @Test func conflictPolicies() async throws {
        let t = try TempDir()
        let src = try t.file("src/f.txt", "new", modified: Date(timeIntervalSince1970: 2_000_000_000))
        try t.file("dst/f.txt", "old", modified: Date(timeIntervalSince1970: 1_000_000_000))
        let dst = t.url.appendingPathComponent("dst")
        let r = Recorder()

        var res = await ops(t, r, overwrite: .never).copy([src], to: dst)
        #expect(try res.skipped == 1 && (t.read("dst/f.txt")) == "old")

        r.conflictAnswer = .skip
        res = await ops(t, r, overwrite: .verify).copy([src], to: dst)
        #expect(try r.conflicts.count == 1 && res.skipped == 1 && (t.read("dst/f.txt")) == "old")

        res = await ops(t, r, overwrite: .older).copy([src], to: dst)
        #expect(try res.done == 1 && (t.read("dst/f.txt")) == "new")

        // Destination is now newer than an older source: OLDER keeps it.
        let older = try t.file("src2/f.txt", "older", modified: Date(timeIntervalSince1970: 500))
        res = await ops(t, r, overwrite: .older).copy([older], to: dst)
        #expect(try res.skipped == 1 && (t.read("dst/f.txt")) == "new")

        res = await ops(t, r, overwrite: .always).copy([older], to: dst)
        #expect(try res.done == 1 && (t.read("dst/f.txt")) == "older")

        r.conflictAnswer = .abort
        res = await ops(t, r, overwrite: .verify).copy([src], to: dst)
        #expect(try res.cancelled && (t.read("dst/f.txt")) == "older")
    }

    @Test func replaceAllAsksOnce() async throws {
        let t = try TempDir()
        let a = try t.file("src/a", "1"), b = try t.file("src/b", "2")
        try t.file("dst/a", "x"); try t.file("dst/b", "y")
        let r = Recorder()
        r.conflictAnswer = .replaceAll
        let res = await ops(t, r).copy([a, b], to: t.url.appendingPathComponent("dst"))
        #expect(res.done == 2 && r.conflicts.count == 1)
        #expect(try t.read("dst/a") == "1" && (t.read("dst/b")) == "2")
    }

    @Test func mergeDirectories() async throws {
        let t = try TempDir()
        try t.file("src/d/new.txt", "n")
        try t.file("dst/d/keep.txt", "k")
        let r = Recorder()
        let res = await ops(t, r).copy([t.url.appendingPathComponent("src/d")], to: t.url.appendingPathComponent("dst"))
        #expect(res.done == 1 && r.conflicts.isEmpty)
        #expect(t.exists("dst/d/new.txt") && t.exists("dst/d/keep.txt"))
    }

    @Test func replacingDirectoryWithFileTrashesIt() async throws {
        let t = try TempDir()
        let src = try t.file("src/x", "file")
        try t.file("dst/x/inner", "dir content")
        let r = Recorder()
        let res = await ops(t, r, overwrite: .always).copy([src], to: t.url.appendingPathComponent("dst"))
        #expect(try res.done == 1 && (t.read("dst/x")) == "file")
        let trashed = try FileManager.default.contentsOfDirectory(atPath: t.url.appendingPathComponent(".Trash-test").path)
        #expect(trashed.count == 1)
    }

    @Test func refusesSelfAndSubdirectory() async throws {
        let t = try TempDir()
        let d = try t.dir("d")
        try t.dir("d/sub")
        let r = Recorder()
        var res = await ops(t, r).copy([d], to: d.appendingPathComponent("sub"))
        #expect(res.failed == 1 && r.errors.count == 1)
        res = await ops(t, r).copy([d], to: t.url)
        #expect(res.failed == 1)
        res = await ops(t, r).move([d], to: d)
        #expect(res.failed == 1)
        #expect(t.exists("d/sub"))
    }

    @Test func moveSameVolume() async throws {
        let t = try TempDir()
        let src = try t.file("a/f.txt", "x")
        try t.dir("b")
        let r = Recorder()
        let res = await ops(t, r).move([src, t.url.appendingPathComponent("a")], to: t.url.appendingPathComponent("b"))
        #expect(res.done == 2)
        #expect(!t.exists("a") && t.exists("b/f.txt") && t.exists("b/a"))
    }

    @Test func moveIntoExistingDirMergesAndRemovesSource() async throws {
        let t = try TempDir()
        try t.file("src/d/one", "1")
        try t.file("dst/d/two", "2")
        let r = Recorder()
        let res = await ops(t, r).move([t.url.appendingPathComponent("src/d")], to: t.url.appendingPathComponent("dst"))
        #expect(res.done == 1)
        #expect(!t.exists("src/d") && t.exists("dst/d/one") && t.exists("dst/d/two"))
    }

    @Test func moveKeepsSourceWhenSomethingWasSkipped() async throws {
        let t = try TempDir()
        try t.file("src/d/one", "new")
        try t.file("dst/d/one", "old")
        let r = Recorder()
        r.conflictAnswer = .skip
        let res = await ops(t, r).move([t.url.appendingPathComponent("src/d")], to: t.url.appendingPathComponent("dst"))
        #expect(res.skipped == 1)
        #expect(try t.exists("src/d/one") && (t.read("dst/d/one")) == "old")
    }

    @Test func unreadableFileAsksAndSkips() async throws {
        let t = try TempDir()
        let f = try t.file("src/secret", "s")
        try t.file("src/ok", "o")
        chmod(f.path, 0)
        defer { chmod(f.path, 0o644) }
        let r = Recorder()
        r.errorAnswer = .skip
        let res = await ops(t, r).copy([t.url.appendingPathComponent("src")], to: try t.dir("dst"))
        #expect(r.errors.count == 1)
        #expect(res.failed == 1)
        #expect(t.exists("dst/src/ok") && !t.exists("dst/src/secret"))
    }

    @Test func cancelStops() async throws {
        let t = try TempDir()
        for i in 0..<50 { try t.file("src/f\(i)", String(repeating: "x", count: 1000)) }
        let r = Recorder()
        let o = ops(t, r)
        let src = t.url.appendingPathComponent("src")
        let dst = try t.dir("dst")
        let task = Task { () -> FileOpResult in
            withUnsafeCurrentTask { $0?.cancel() }
            return await o.copy([src], to: dst)
        }
        let res = await task.value
        #expect(res.cancelled)
        #expect(!t.exists("dst/src/f49"))
    }

    @Test func deleteToFakeTrashAndForReal() async throws {
        let t = try TempDir()
        let a = try t.file("a"), b = try t.file("b")
        let r = Recorder()
        var res = await ops(t, r).delete([a])
        #expect(res.done == 1 && !t.exists("a"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: t.url.appendingPathComponent(".Trash-test").path).count == 1)
        var o = ops(t, r); o.options.toTrash = false
        res = await o.delete([b])
        #expect(res.done == 1 && !t.exists("b"))
    }

    @Test func smallOperations() throws {
        let t = try TempDir()
        let f = try t.file("doc.txt", "x")
        let renamed = try FileOperations.rename(f, to: "Doc.txt") // case-only rename
        #expect(renamed.lastPathComponent == "Doc.txt")
        try t.file("other.txt")
        #expect(throws: FileOpError.self) { try FileOperations.rename(renamed, to: "other.txt") }
        #expect(throws: FileOpError.self) { try FileOperations.rename(renamed, to: "a/b") }

        _ = try FileOperations.makeDirectory(named: "New", in: t.url)
        #expect(throws: FileOpError.self) { try FileOperations.makeDirectory(named: "New", in: t.url) }
        _ = try FileOperations.makeDirectory(named: "x/y", in: t.url)
        #expect(t.exists("x/y"))

        let date = Date(timeIntervalSince1970: 1_234_567_890)
        try FileOperations.touch(t.url.appendingPathComponent("empty"), date: date)
        #expect(t.exists("empty"))
        try FileOperations.touch(t.url.appendingPathComponent("Doc.txt"), date: date)
        let attrs = try FileManager.default.attributesOfItem(atPath: t.url.appendingPathComponent("Doc.txt").path)
        #expect((attrs[.modificationDate] as! Date) == date)

        #expect(FileOperations.duplicateName(for: "Doc.txt", in: t.url) == "Doc copy.txt")
        try t.file("Doc copy.txt")
        #expect(FileOperations.duplicateName(for: "Doc.txt", in: t.url) == "Doc copy 2.txt")
        #expect(FileOperations.duplicateName(for: "New", in: t.url) == "New copy")
        #expect(FileOperations.duplicateName(for: ".zshrc", in: t.url) == ".zshrc copy")
    }

    @Test func duplicate() async throws {
        let t = try TempDir()
        let f = try t.file("a.txt", "1")
        let r = Recorder()
        let res = await ops(t, r).duplicate([f])
        #expect(try res.done == 1 && (t.read("a copy.txt")) == "1")
    }

    @Test func measure() throws {
        let t = try TempDir()
        try t.file("d/a", "123")
        try t.file("d/e/b", "45")
        let m = FileOperations.measure([t.url.appendingPathComponent("d")])
        #expect(m == { var x = Measurement(); x.files = 2; x.dirs = 2; x.bytes = 5; return x }())
    }

    @Test func largeFileReportsProgressInside() async throws {
        let t = try TempDir()
        Run.reportInterval = 0
        defer { Run.reportInterval = 0.05 }
        let big = t.url.appendingPathComponent("big.bin")
        try Data(count: 64 << 20).write(to: big)
        let r = Recorder()
        var o = ops(t, r)
        o.options.keepAttributes = false // no clone: data is really copied
        let res = await o.copy([big], to: try t.dir("dst"))
        #expect(res.done == 1)
        let partial = r.progress.filter { $0.doneBytes > 0 && $0.doneBytes < 64 << 20 }
        #expect(!partial.isEmpty)
        #expect(FileOperations.sameContents(big, t.url.appendingPathComponent("dst/big.bin")))
    }
}
