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

@Suite(.serialized) struct FileOpsTests {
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

/// Counts calls; thread-safe.
final class Counter: @unchecked Sendable {
    let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.withLock { n += 1; return n } }
}

@Suite struct FileOpTypeTests {
    @Test func optionsFromConfig() {
        var c = ROConfig.defaults
        c.copy.overwrite = .never; c.copy.keepDates = false; c.copy.keepAttributes = false
        c.copy.verify = true; c.delete.toTrash = false
        let o = FileOpOptions(c)
        #expect(o.overwrite == .never && !o.keepDates && !o.keepAttributes && o.verify && !o.toTrash)
    }

    @Test func progressFraction() {
        var p = FileOpProgress()
        #expect(p.fraction == 0)
        p.totalFiles = 4; p.doneFiles = 1
        #expect(p.fraction == 0.25)
        p.doneFiles = 9
        #expect(p.fraction == 1)
        p.totalBytes = 10; p.doneBytes = 5
        #expect(p.fraction == 0.5)
    }

    @Test func defaultHandlers() async {
        let h = FileOpHandlers()
        h.progress(FileOpProgress())
        let url = URL(fileURLWithPath: "/x")
        let c = Conflict(source: url, destination: url, sourceDate: nil, destinationDate: nil, sourceSize: 0, destinationSize: 0)
        #expect(await h.conflict(c) == .skip)
        #expect(await h.error(FileOpFailure(url: url, message: "m")) == .skip)
    }

    @Test func resultSummary() {
        var r = FileOpResult()
        #expect(r.summary == "0 done")
        r.done = 3; r.skipped = 1; r.failed = 2; r.cancelled = true
        #expect(r.summary == "3 done, 1 skipped, 2 failed, cancelled")
    }

    @Test func messageForErrors() {
        #expect(FileOperations.message(FileOpError("plain")) == "plain")
        let ns = NSError(domain: "x", code: 1, userInfo: [NSLocalizedDescriptionKey: "boom"])
        #expect(FileOperations.message(ns) == "boom")
    }
}

@Suite struct FileOpFailureTests {
    func ops(_ r: Recorder, trash: @escaping @Sendable (URL) throws -> Void) -> FileOperations {
        FileOperations(options: FileOpOptions(), handlers: r.handlers, trash: trash)
    }

    @Test func copyingAnUnreadableFolderIsAnError() async throws {
        let t = try TempDir()
        let src = try t.dir("src")
        try t.file("src/inside", "x")
        let dst = try t.dir("dst")
        try FileManager.default.setAttributes([.posixPermissions: 0o300], ofItemAtPath: src.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: src.path) }
        let r = Recorder()
        r.errorAnswer = .skip
        let res = await ops(r, trash: fakeTrash(t)).copy([src], to: dst)
        #expect(r.errors.count == 1)
        #expect(res.done == 0)

        // Merging into an existing folder reports it too.
        let r2 = Recorder()
        r2.errorAnswer = .skip
        _ = await ops(r2, trash: fakeTrash(t)).copy([src], to: dst)
        #expect(r2.errors.count == 1)
    }

    @Test func deleteRetriesAfterAFailure() async throws {
        let t = try TempDir()
        let a = try t.file("a")
        let calls = Counter()
        let trash = fakeTrash(t)
        let r = Recorder()
        r.errorAnswer = .retry
        let res = await ops(r) { url in
            if calls.next() == 1 { throw FileOpError("busy") }
            try trash(url)
        }.delete([a])
        #expect(res.done == 1 && !t.exists("a"))
        #expect(r.errors.map(\.message) == ["busy"])
    }

    @Test func deleteSkipsAndAborts() async throws {
        let t = try TempDir()
        let a = try t.file("a"), b = try t.file("b")
        let r = Recorder()
        r.errorAnswer = .skip
        var res = await ops(r) { _ in throw FileOpError("no") }.delete([a, b])
        #expect(res.skipped == 2 && res.done == 0 && r.errors.count == 2)

        r.errorAnswer = .abort
        res = await ops(r) { _ in throw FileOpError("no") }.delete([a, b])
        #expect(res.cancelled && res.done == 0 && res.skipped == 0)
        #expect(r.errors.count == 3) // stopped after the first item
        #expect(t.exists("a") && t.exists("b"))
    }

    @Test func deleteForRealReportsFileSystemErrors() async throws {
        let t = try TempDir()
        let r = Recorder()
        var o = ops(r, trash: fakeTrash(t))
        o.options.toTrash = false
        let res = await o.delete([t.url.appendingPathComponent("missing")])
        #expect(res.skipped == 1)
        #expect(r.errors.count == 1 && !(r.errors.first?.message.isEmpty ?? true))
    }

    @Test func touchInMissingDirectoryFails() throws {
        let t = try TempDir()
        #expect(throws: FileOpError.self) { try FileOperations.touch(t.url.appendingPathComponent("no/such/file")) }
    }

    @Test func missingSourceIsReported() async throws {
        let t = try TempDir()
        let r = Recorder()
        let res = await ops(r, trash: fakeTrash(t)).copy([t.url.appendingPathComponent("ghost")], to: try t.dir("dst"))
        #expect(res.skipped == 1 && res.failed == 1)
        #expect(r.errors.map(\.message) == ["Cannot read ghost"])
    }

    @Test func moveIntoReadOnlyDirectoryFails() async throws {
        let t = try TempDir()
        let src = try t.file("f.txt", "x")
        let dst = try t.dir("ro")
        chmod(dst.path, 0o555)
        defer { chmod(dst.path, 0o755) }
        let r = Recorder()
        let res = await ops(r, trash: fakeTrash(t)).move([src], to: dst)
        #expect(res.skipped == 1 && res.failed == 1)
        #expect(r.errors.first?.message == "f.txt: Permission denied")
        #expect(t.exists("f.txt") && !t.exists("ro/f.txt"))
    }

    @Test func replaceFailsWhenDirectoryCannotBeRemoved() async throws {
        let t = try TempDir()
        let src = try t.file("src/x", "file")
        try t.file("dst/x/inner", "dir content")
        let r = Recorder()
        var o = ops(r) { _ in } // a "trash" that leaves the directory in place
        o.options.overwrite = .always
        let res = await o.copy([src], to: t.url.appendingPathComponent("dst"))
        #expect(res.skipped == 1 && res.failed == 1 && r.errors.count == 1)
        #expect(t.exists("dst/x/inner"))
        let names = try FileManager.default.contentsOfDirectory(atPath: t.url.appendingPathComponent("dst").path)
        #expect(names == ["x"]) // the temporary copy was removed
    }

    @Test func copyIntoExistingChildThroughLink() async throws {
        let t = try TempDir()
        try t.file("src/x/c", "new")
        try t.file("src/x/d", "added")
        try t.file("real/c", "old")
        try t.dir("dst")
        try FileManager.default.createSymbolicLink(atPath: t.url.appendingPathComponent("dst/x").path,
                                                   withDestinationPath: t.url.appendingPathComponent("real").path)
        let r = Recorder()
        var o = ops(r) { _ in } // keeps the link, so the copy goes through it
        o.options.overwrite = .always
        let res = await o.copy([t.url.appendingPathComponent("src/x")], to: t.url.appendingPathComponent("dst"))
        #expect(res.done == 1 && r.errors.isEmpty)
        #expect(try t.read("real/c") == "new" && (t.read("real/d")) == "added")
    }

    @Test func datesAndAttributesOptions() async throws {
        let old = Date(timeIntervalSince1970: 1_000_000_000)
        for (keepDates, keepAttributes) in [(false, true), (false, false), (true, false)] {
            let t = try TempDir()
            try t.file("d/f", "x", modified: old)
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: t.url.appendingPathComponent("d").path)
            let r = Recorder()
            var o = ops(r, trash: fakeTrash(t))
            o.options.keepDates = keepDates
            o.options.keepAttributes = keepAttributes
            let res = await o.copy([t.url.appendingPathComponent("d")], to: try t.dir("dst"))
            #expect(res.done == 1)
            for p in ["dst/d", "dst/d/f"] {
                let date = try FileManager.default.attributesOfItem(atPath: t.url.appendingPathComponent(p).path)[.modificationDate] as! Date
                #expect((date == old) == keepDates, "\(p) keepDates=\(keepDates) keepAttributes=\(keepAttributes)")
            }
        }
    }

    @Test func measureUnreadableDirectory() throws {
        let t = try TempDir()
        let d = try t.dir("locked")
        try t.file("locked/f", "123")
        chmod(d.path, 0)
        defer { chmod(d.path, 0o755) }
        let m = FileOperations.measure([d])
        #expect(m.dirs == 1 && m.files == 0)
    }

    @Test func duplicateNameOfHiddenFileWithExtension() throws {
        let t = try TempDir()
        #expect(FileOperations.duplicateName(for: ".env.local", in: t.url) == ".env copy.local")
    }

    @Test func attributesOfMissingFile() {
        let missing = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")
        #expect(!FileOperations.isLocked(missing))
        #expect(FileOperations.tags(of: missing).isEmpty)
        #expect(Permissions.of(missing) == nil)
    }
}

extension FileOpsTests {
    /// Big enough that copyfile reports progress before the data is complete.
    func bigFile(_ t: TempDir) throws -> URL {
        let big = t.url.appendingPathComponent("big.bin")
        try Data(count: 64 << 20).write(to: big)
        return big
    }

    @Test func verifyFailureCanBeRetried() async throws {
        let t = try TempDir()
        Run.reportInterval = 0
        defer { Run.reportInterval = 0.05 }
        let big = try bigFile(t)
        let changed = Counter()
        let errors = Recorder()
        let handlers = FileOpHandlers(
            progress: { p in
                // Change the source behind the copy once, so verify sees a difference.
                guard p.doneBytes > 0, p.doneBytes < p.totalBytes, changed.next() == 1,
                      let h = FileHandle(forWritingAtPath: big.path) else { return }
                try? h.write(contentsOf: Data([0xFF]))
                try? h.close()
            },
            error: { e in errors.lock.withLock { errors.errors.append(e) }; return .retry })
        var o = FileOperations(options: FileOpOptions(), handlers: handlers, trash: fakeTrash(t))
        o.options.verify = true
        o.options.keepAttributes = false // no clone: data is really copied
        let res = await o.copy([big], to: try t.dir("dst"))
        #expect(res.done == 1 && res.failed == 0)
        #expect(errors.errors.map(\.message) == ["Verify failed: big.bin differs from the source"])
        #expect(FileOperations.sameContents(big, t.url.appendingPathComponent("dst/big.bin")))
    }

    @Test func cancelDuringFileCopy() async throws {
        let t = try TempDir()
        Run.reportInterval = 0
        defer { Run.reportInterval = 0.05 }
        let big = try bigFile(t)
        let dst = try t.dir("dst")
        let handlers = FileOpHandlers(progress: { p in
            if p.doneBytes > 0, p.doneBytes < p.totalBytes { withUnsafeCurrentTask { $0?.cancel() } }
        })
        var o = FileOperations(options: FileOpOptions(), handlers: handlers, trash: fakeTrash(t))
        o.options.keepAttributes = false
        let res = await Task { await o.copy([big], to: dst) }.value
        #expect(res.cancelled && res.done == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dst.path).isEmpty)
    }
}

@Test func fileOpErrorShowsItsMessage() {
    #expect(Format.error(FileOpError("x already exists")) == "x already exists")
}
