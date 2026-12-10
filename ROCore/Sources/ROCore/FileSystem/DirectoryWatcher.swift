import CoreServices
import Foundation

/// Calls `onChange` when a directory's entries change: added, removed, renamed,
/// or changed themselves (size, date, permissions, tags). Uses FSEvents with
/// file events; changes deeper down the tree are ignored.
public final class DirectoryWatcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "RO.DirectoryWatcher")
    private let box: Box

    /// What the C callback needs; retained by the stream's context.
    final class Box {
        let directory: String
        let onChange: @Sendable () -> Void
        init(directory: String, onChange: @escaping @Sendable () -> Void) {
            self.directory = directory
            self.onChange = onChange
        }

        /// True if `path` is the directory itself or one of its direct entries.
        func concerns(_ path: String) -> Bool {
            let p = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
            if p == directory { return true }
            let parent = (p as NSString).deletingLastPathComponent
            return parent == directory
        }
    }

    public init(url: URL, onChange: @escaping @Sendable () -> Void) {
        // The real path, as FSEvents reports it (Foundation would turn /private/tmp into /tmp).
        let dir = realpath(url.path, nil).map { p in defer { free(p) }; return String(cString: p) } ?? url.path
        box = Box(directory: dir == "/" ? "/" : dir, onChange: onChange)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(box).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                _ = Unmanaged<Box>.fromOpaque(info).retain()
                return UnsafeRawPointer(info)
            },
            release: { info in
                guard let info else { return }
                Unmanaged<Box>.fromOpaque(info).release()
            },
            copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let box = Unmanaged<Box>.fromOpaque(info).takeUnretainedValue()
            let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            if list.prefix(count).contains(where: box.concerns) { box.onChange() }
        }
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard let s = FSEventStreamCreate(nil, callback, &context, [dir] as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.1, flags) else { return }
        FSEventStreamSetDispatchQueue(s, queue)
        FSEventStreamStart(s)
        stream = s
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
