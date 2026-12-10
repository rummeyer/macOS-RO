import Darwin
import Foundation

/// Copy, move, delete and the small operations, with progress, cancellation
/// (cancel the surrounding `Task`), overwrite policy and per-file error
/// handling. Nothing is removed from a source before its copy succeeded.
public struct FileOperations: Sendable {
    public var options: FileOpOptions
    public var handlers: FileOpHandlers
    /// Moves an item to the Trash. Replaceable so tests never touch the real Trash.
    public var trash: @Sendable (URL) throws -> Void

    public init(options: FileOpOptions = .init(), handlers: FileOpHandlers = .init(),
                trash: @escaping @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) {
        self.options = options
        self.handlers = handlers
        self.trash = trash
    }

    // MARK: Public operations

    /// Copies each item into `directory`; `names` gives a new name per source (COPYAS).
    public func copy(_ items: [URL], to directory: URL, names: [URL: String] = [:]) async -> FileOpResult {
        await transferAll(items, to: directory, names: names, move: false)
    }

    /// Moves each item into `directory` (rename on the same volume, else copy + delete).
    public func move(_ items: [URL], to directory: URL, names: [URL: String] = [:]) async -> FileOpResult {
        await transferAll(items, to: directory, names: names, move: true)
    }

    /// Deletes items: to the Trash if `options.toTrash`, else for real.
    public func delete(_ items: [URL]) async -> FileOpResult {
        let run = Run(handlers: handlers)
        run.progress.totalFiles = items.count
        var result = FileOpResult()
        for item in items {
            if Task.isCancelled { result.cancelled = true; break }
            run.progress.current = item.lastPathComponent
            run.report()
            do {
                let ok: Void? = try await run.attempt(item) {
                    if options.toTrash { try trash(item) } else { try FileManager.default.removeItem(at: item) }
                }
                if ok != nil { result.done += 1; result.completed.append(item) } else { result.skipped += 1 }
            } catch {
                result.cancelled = true
                break
            }
            run.progress.doneFiles += 1
            run.report()
        }
        return result
    }

    /// Counts files, directories and bytes below the items (symlinks are not followed).
    public static func measure(_ items: [URL]) -> Measurement {
        var m = Measurement()
        for item in items {
            if Task.isCancelled { break }
            measure(item, into: &m)
        }
        return m
    }

    // MARK: Small operations

    public static func rename(_ url: URL, to newName: String) throws -> URL {
        try validateName(newName)
        let dst = url.deletingLastPathComponent().appendingPathComponent(newName)
        let caseOnly = dst.path.lowercased() == url.path.lowercased()
        if !caseOnly, exists(dst) { throw FileOpError(L10n.text("%@ already exists", newName)) }
        try FileManager.default.moveItem(at: url, to: dst)
        return dst
    }

    public static func makeDirectory(named name: String, in directory: URL) throws -> URL {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("/") else { throw FileOpError(L10n.text("Invalid name: %@", name)) }
        let dst = directory.appendingPathComponent(trimmed, isDirectory: true)
        if exists(dst) { throw FileOpError(L10n.text("%@ already exists", trimmed)) }
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: trimmed.contains("/"))
        return dst
    }

    /// Sets the modification date, creating an empty file if `url` does not exist (TOUCH).
    public static func touch(_ url: URL, date: Date = Date()) throws {
        if exists(url) {
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        } else {
            guard FileManager.default.createFile(atPath: url.path, contents: Data()) else {
                throw FileOpError(L10n.text("Cannot create %@", url.lastPathComponent))
            }
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        }
    }

    /// "name copy.ext", "name copy 2.ext", … — the first name that is free in `directory`.
    public static func duplicateName(for name: String, in directory: URL) -> String {
        let ext = (name as NSString).pathExtension
        let base = ext.isEmpty || name.hasPrefix(".") && !name.dropFirst().contains(".")
            ? name : (name as NSString).deletingPathExtension
        let suffix = base == name ? "" : "." + ext
        var n = 1
        while true {
            let candidate = n == 1 ? "\(base) copy\(suffix)" : "\(base) copy \(n)\(suffix)"
            if !exists(directory.appendingPathComponent(candidate)) { return candidate }
            n += 1
        }
    }

    /// Duplicates items in place (DUP).
    public func duplicate(_ items: [URL]) async -> FileOpResult {
        var result = FileOpResult()
        for item in items {
            let dir = item.deletingLastPathComponent()
            let r = await copy([item], to: dir, names: [item: Self.duplicateName(for: item.lastPathComponent, in: dir)])
            result.done += r.done; result.skipped += r.skipped; result.failed += r.failed
            result.completed += r.completed
            if r.cancelled { result.cancelled = true; break }
        }
        return result
    }

    static func validateName(_ name: String) throws {
        if name.isEmpty || name.contains("/") || name == "." || name == ".." {
            throw FileOpError(L10n.text("Invalid name: %@", name))
        }
    }

    static func exists(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0
    }

    // MARK: Transfer

    private func transferAll(_ items: [URL], to directory: URL, names: [URL: String], move: Bool) async -> FileOpResult {
        let run = Run(handlers: handlers)
        var result = FileOpResult()
        let m = Self.measure(items)
        run.progress.totalFiles = m.files + m.dirs
        run.progress.totalBytes = m.bytes
        run.report()
        let dirPath = directory.standardizedFileURL.resolvingSymlinksInPath().path
        for item in items {
            if Task.isCancelled { result.cancelled = true; break }
            let name = names[item] ?? item.lastPathComponent
            let dst = directory.appendingPathComponent(name)
            let srcPath = item.standardizedFileURL.resolvingSymlinksInPath().path
            if srcPath == dst.standardizedFileURL.resolvingSymlinksInPath().path {
                if await run.fail(item, L10n.text("Source and destination are the same")) { result.cancelled = true; break }
                result.failed += 1
                continue
            }
            if dirPath == srcPath || dirPath.hasPrefix(srcPath + "/") {
                if await run.fail(item, move ? L10n.text("Cannot move a directory into itself")
                                             : L10n.text("Cannot copy a directory into itself")) { result.cancelled = true; break }
                result.failed += 1
                continue
            }
            do {
                let ok = try await transfer(item, to: dst, move: move, run: run)
                if ok { result.done += 1; result.completed.append(item) } else { result.skipped += 1 }
            } catch {
                result.cancelled = true
                break
            }
        }
        result.failed += run.failures
        run.progress.current = ""
        run.report()
        return result
    }

    /// Returns true if the item and everything below it was transferred.
    private func transfer(_ src: URL, to dst: URL, move: Bool, run: Run) async throws(Abort) -> Bool {
        try run.checkCancelled()
        run.progress.current = src.lastPathComponent
        run.report()
        guard let s = Self.info(src) else {
            _ = try await run.attempt(src) { throw FileOpError(L10n.text("Cannot read %@", src.lastPathComponent)) }
            return false
        }
        if let d = Self.info(dst) {
            if s.isDir && d.isDir {
                // Merge directories.
                // An unreadable folder is an error, not an empty one.
                guard let children = try await run.attempt(src, { try Self.listChildren(of: src) }) else { return false }
                var ok = true
                for child in children {
                    ok = try await transfer(child, to: dst.appendingPathComponent(child.lastPathComponent), move: move, run: run) && ok
                }
                run.addDone(files: 1, bytes: 0)
                if ok {
                    if move { _ = try await run.attempt(src) { try FileManager.default.removeItem(at: src) } }
                    else { copyMetadata(src, dst) }
                }
                return ok
            }
            switch try await decide(src: src, s: s, dst: dst, d: d, run: run) {
            case false:
                let m = Self.measure([src])
                run.addDone(files: m.files + m.dirs, bytes: m.bytes)
                return false
            case true:
                // A directory on either side cannot be replaced atomically: remove it first.
                if d.isDir || s.isDir {
                    let removed: Void? = try await run.attempt(dst) {
                        if options.toTrash { try trash(dst) } else { try FileManager.default.removeItem(at: dst) }
                    }
                    if removed == nil { return false }
                }
            }
        }
        if move {
            if Darwin.rename(src.path, dst.path) == 0 {
                let m = Self.measure([dst])
                run.addDone(files: m.files + m.dirs, bytes: m.bytes)
                return true
            }
            if errno != EXDEV {
                let err = errno
                _ = try await run.attempt(src) { throw Self.posixError(err, src) }
                return false
            }
        }
        let ok = try await copyTree(src, s, to: dst, run: run)
        if ok && move {
            let removed: Void? = try await run.attempt(src) { try FileManager.default.removeItem(at: src) }
            return removed != nil
        }
        return ok
    }

    /// Copies a file, link or directory tree to a destination that does not exist (or a file to replace).
    private func copyTree(_ src: URL, _ s: ItemInfo, to dst: URL, run: Run) async throws(Abort) -> Bool {
        try run.checkCancelled()
        run.progress.current = src.lastPathComponent
        run.report()
        if s.isDir {
            let made: Void? = try await run.attempt(dst) {
                if !Self.exists(dst) { try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: false) }
            }
            if made == nil { return false }
            guard let children = try await run.attempt(src, { try Self.listChildren(of: src) }) else { return false }
            var ok = true
            for child in children {
                let childDst = dst.appendingPathComponent(child.lastPathComponent)
                guard let ci = Self.info(child) else { ok = false; continue }
                if Self.exists(childDst) {
                    ok = try await transfer(child, to: childDst, move: false, run: run) && ok
                } else {
                    ok = try await copyTree(child, ci, to: childDst, run: run) && ok
                }
            }
            run.addDone(files: 1, bytes: 0)
            copyMetadata(src, dst)
            return ok
        }
        while true {
            do {
                try copyFile(src, to: dst, size: s.size, run: run)
                if options.verify, !s.isLink, !Self.sameContents(src, dst) {
                    throw FileOpError(L10n.text("Verify failed: %@ differs from the source", dst.lastPathComponent))
                }
                run.addDone(files: 1, bytes: s.size)
                return true
            } catch is Abort {
                throw Abort()
            } catch {
                switch await handlers.error(FileOpFailure(url: src, message: Self.message(error))) {
                case .retry: continue
                case .skip: run.failures += 1; run.addDone(files: 1, bytes: s.size); return false
                case .abort: throw Abort()
                }
            }
        }
    }

    /// Copies one file or link via a temporary name, then renames it into place
    /// so an existing destination is only replaced by a complete copy.
    private func copyFile(_ src: URL, to dst: URL, size: Int64, run: Run) throws {
        let tmp = dst.deletingLastPathComponent().appendingPathComponent(".ro-\(UUID().uuidString)-\(dst.lastPathComponent)")
        let flagsData: UInt32 = 1 << 3
        let flagsStat: UInt32 = 1 << 1, flagsACL: UInt32 = 1 << 0, flagsXattr: UInt32 = 1 << 2
        let nofollow: UInt32 = (1 << 18) | (1 << 19)
        let excl: UInt32 = 1 << 17
        let clone: UInt32 = 1 << 24
        var flags = flagsData | nofollow | excl
        if options.keepAttributes { flags |= flagsStat | flagsACL | flagsXattr }
        else if options.keepDates { flags |= flagsStat }
        if options.keepAttributes && options.keepDates { flags |= clone }

        let box = ProgressBox(run: run, base: run.progress.doneBytes)
        let state = copyfile_state_alloc()
        defer { copyfile_state_free(state) }
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        let callback: copyfile_callback_t = { what, stage, state, _, _, ctx in
            guard let ctx else { return 0 }
            let box = Unmanaged<ProgressBox>.fromOpaque(ctx).takeUnretainedValue()
            if what == 4 /* COPYFILE_COPY_DATA */ && stage == 4 /* COPYFILE_PROGRESS */ {
                var copied: off_t = 0
                copyfile_state_get(state, 8 /* COPYFILE_STATE_COPIED */, &copied)
                box.update(Int64(copied))
            }
            return Task.isCancelled ? 2 /* COPYFILE_QUIT */ : 0 /* COPYFILE_CONTINUE */
        }
        // The callback and context are passed by value, not by reference.
        copyfile_state_set(state, 6 /* COPYFILE_STATE_STATUS_CB */, unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, 7 /* COPYFILE_STATE_STATUS_CTX */, ctx)
        let rc = withExtendedLifetime(box) { copyfile(src.path, tmp.path, state, flags) }
        if rc != 0 {
            let err = errno
            try? FileManager.default.removeItem(at: tmp)
            if Task.isCancelled { throw Abort() }
            throw Self.posixError(err, src)
        }
        if !options.keepDates {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: tmp.path)
        }
        if Darwin.rename(tmp.path, dst.path) != 0 {
            let err = errno
            try? FileManager.default.removeItem(at: tmp)
            throw Self.posixError(err, dst)
        }
        run.progress.doneBytes = box.base
    }

    private func copyMetadata(_ src: URL, _ dst: URL) {
        guard options.keepAttributes || options.keepDates else { return }
        var flags: UInt32 = (1 << 18) | (1 << 19) // NOFOLLOW
        if options.keepAttributes { flags |= (1 << 0) | (1 << 1) | (1 << 2) } else { flags |= 1 << 1 }
        _ = copyfile(src.path, dst.path, nil, flags)
        if !options.keepDates {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: dst.path)
        }
    }

    /// Returns true to replace, false to skip.
    private func decide(src: URL, s: ItemInfo, dst: URL, d: ItemInfo, run: Run) async throws(Abort) -> Bool {
        if let all = run.conflictAll { return all }
        switch options.overwrite {
        case .always: return true
        case .never: return false
        case .older: return (d.modified ?? .distantPast) < (s.modified ?? .distantPast)
        case .verify:
            run.report(force: true)
            let c = Conflict(source: src, destination: dst, sourceDate: s.modified, destinationDate: d.modified,
                             sourceSize: s.size, destinationSize: d.size)
            switch await handlers.conflict(c) {
            case .replace: return true
            case .skip: return false
            case .replaceAll: run.conflictAll = true; return true
            case .skipAll: run.conflictAll = false; return false
            case .abort: throw Abort()
            }
        }
    }

    // MARK: Helpers

    struct ItemInfo {
        var isDir: Bool
        var isLink: Bool
        var size: Int64
        var modified: Date?
    }

    static func info(_ url: URL) -> ItemInfo? {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return nil }
        let type = st.st_mode & S_IFMT
        return ItemInfo(isDir: type == S_IFDIR, isLink: type == S_IFLNK, size: Int64(st.st_size),
                        modified: Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec)
                                       + TimeInterval(st.st_mtimespec.tv_nsec) / 1e9))
    }

    /// The items in a directory; throws if it cannot be read.
    static func listChildren(of url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted().map { url.appendingPathComponent($0) }
    }

    static func children(of url: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
            .sorted().map { url.appendingPathComponent($0) }
    }

    static func measure(_ url: URL, into m: inout Measurement) {
        guard let i = info(url) else { return }
        if i.isDir {
            m.dirs += 1
            for child in children(of: url) {
                if Task.isCancelled { return }
                measure(child, into: &m)
            }
        } else {
            m.files += 1
            m.bytes += i.size
        }
    }

    static func sameContents(_ a: URL, _ b: URL) -> Bool {
        guard let fa = FileHandle(forReadingAtPath: a.path), let fb = FileHandle(forReadingAtPath: b.path) else { return false }
        defer { try? fa.close(); try? fb.close() }
        while true {
            let da = (try? fa.read(upToCount: 1 << 20)) ?? nil
            let db = (try? fb.read(upToCount: 1 << 20)) ?? nil
            if da != db { return false }
            if da == nil || da!.isEmpty { return true }
        }
    }

    static func posixError(_ code: Int32, _ url: URL) -> FileOpError {
        FileOpError("\(url.lastPathComponent): \(String(cString: strerror(code)))")
    }

    static func message(_ error: Error) -> String {
        if let e = error as? FileOpError { return e.message }
        return Format.error(error)
    }
}

struct Abort: Error {}

/// Mutable state of one running operation (lives in one task).
final class Run: @unchecked Sendable {
    let handlers: FileOpHandlers
    var progress = FileOpProgress()
    var failures = 0
    /// Remembered "Replace All" (true) / "Skip All" (false).
    var conflictAll: Bool?
    private var lastReport = Date.distantPast

    init(handlers: FileOpHandlers) { self.handlers = handlers }

    func checkCancelled() throws(Abort) {
        if Task.isCancelled { throw Abort() }
    }

    func addDone(files: Int, bytes: Int64) {
        progress.doneFiles += files
        progress.doneBytes += bytes
        report()
    }

    /// Minimum time between progress reports (tests set it to 0).
    nonisolated(unsafe) static var reportInterval: TimeInterval = 0.05

    /// Reports progress, at most every `reportInterval` (always at the end).
    func report(force: Bool = false) {
        let now = Date()
        if force || now.timeIntervalSince(lastReport) >= Self.reportInterval || progress.doneFiles >= progress.totalFiles {
            lastReport = now
            handlers.progress(progress)
        }
    }

    /// Runs `body`, asking on failure: nil = skipped; throws Abort to stop everything.
    func attempt<T>(_ url: URL, _ body: () throws -> T) async throws(Abort) -> T? {
        while true {
            if Task.isCancelled { throw Abort() }
            do { return try body() } catch {
                report(force: true)
                switch await handlers.error(FileOpFailure(url: url, message: FileOperations.message(error))) {
                case .retry: continue
                case .skip: failures += 1; return nil
                case .abort: throw Abort()
                }
            }
        }
    }

    /// Reports a failure that cannot be retried; returns true if the user aborts.
    func fail(_ url: URL, _ message: String) async -> Bool {
        await handlers.error(FileOpFailure(url: url, message: message)) == .abort
    }
}

/// Context for copyfile's progress callback.
final class ProgressBox: @unchecked Sendable {
    let run: Run
    let base: Int64
    init(run: Run, base: Int64) { self.run = run; self.base = base }
    func update(_ copied: Int64) {
        run.progress.doneBytes = base + copied
        run.report()
    }
}
