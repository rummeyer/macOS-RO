import Foundation
import Observation

public enum Side: String, Codable, CaseIterable, Sendable {
    case left, right
    public var other: Side { self == .left ? .right : .left }
}

/// The three pages of a pane (RO's register group).
public enum PanePage: String, Codable, CaseIterable, Sendable {
    case directory, buffers, volumes
}

/// One directory pane: what is loaded, how it is sorted, what is selected.
@MainActor @Observable
public final class Pane {
    public let side: Side
    public private(set) var url: URL?
    public private(set) var entries: [Entry] = []
    public var selection: Set<Entry.ID> = []
    public var sort: SortSpec { didSet { if sort != oldValue { entries = sort.sorted(entries) } } }
    public var showHidden: Bool
    public var page: PanePage = .directory
    /// Visited paths, newest first (RO's Buffers page).
    public private(set) var history: [URL] = []
    public var historyLimit: Int
    public private(set) var volume: VolumeInfo?
    /// Set while the pane shows the inside of an archive (read-only).
    public private(set) var archive: ArchiveLocation?
    public private(set) var isLoading = false
    /// Reload automatically when the directory changes on disk.
    public var autoRefresh = false {
        didSet { if autoRefresh != oldValue { watch(autoRefresh ? watchedDirectory : nil) } }
    }
    private var generation = 0
    /// Target of the load in progress, if any.
    private var loadingURL: URL?
    /// Superseded loads waiting for the newest one to finish.
    @ObservationIgnored private var settleWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var watcher: DirectoryWatcher?
    @ObservationIgnored private var refreshPending = false

    public init(side: Side, sort: SortSpec = SortSpec(), showHidden: Bool = false, historyLimit: Int = 50) {
        self.side = side
        self.sort = sort
        self.showHidden = showHidden
        self.historyLimit = historyLimit
    }

    // MARK: Loading

    /// Loads a directory. On error the pane keeps showing what it showed before.
    public func load(_ newURL: URL) async throws {
        let target = newURL.standardizedFileURL
        let showHidden = self.showHidden
        let cached = archive
        generation += 1
        let myGeneration = generation
        isLoading = true
        loadingURL = target
        defer {
            if myGeneration == generation {
                isLoading = false
                loadingURL = nil
                let waiters = settleWaiters
                settleWaiters = []
                waiters.forEach { $0.resume() }
            }
        }
        let loaded = try await Task.detached(priority: .userInitiated) { () throws -> ([Entry], VolumeInfo?, ArchiveLocation?) in
            // A real directory, or a path inside an archive.
            if let location = try ArchiveReader.locate(target, cached: cached) {
                return (ArchiveReader.entries(location, showHidden: showHidden), VolumeInfo.of(location.file), location)
            }
            return (try DirectoryLoader.load(target, showHidden: showHidden), VolumeInfo.of(target), nil)
        }.value
        guard myGeneration == generation else {
            // A newer load won: return once it is done, so callers see the final state.
            if isLoading { await withCheckedContinuation { settleWaiters.append($0) } }
            return
        }
        let same = target == url
        url = target
        entries = sort.sorted(loaded.0)
        volume = loaded.1
        archive = loaded.2
        if same {
            let names = Set(entries.map(\.id))
            selection = selection.intersection(names)
        } else {
            selection = []
            remember(target)
            if autoRefresh { watch(watchedDirectory) }
        }
        page = .directory
    }

    /// The directory to watch: none inside an archive (it is read-only).
    private var watchedDirectory: URL? { archive == nil ? url : nil }

    private func watch(_ dir: URL?) {
        watcher = dir.map { url in
            DirectoryWatcher(url: url) { [weak self] in
                Task { @MainActor in self?.scheduleRefresh() }
            }
        }
    }

    /// Coalesces bursts of changes (e.g. during a copy) into one reload.
    private func scheduleRefresh() {
        guard !refreshPending else { return }
        refreshPending = true
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            refreshPending = false
            try? await reload()
        }
    }

    /// Reads the directory again. While a load is in progress (the user is
    /// changing directories), its target is reloaded instead, so a refresh
    /// never takes the pane back to where it was.
    public func reload() async throws {
        guard let target = loadingURL ?? url else { return }
        try await load(target)
    }

    public func parent() async throws {
        guard let url else { return }
        let up = url.deletingLastPathComponent().standardizedFileURL
        let previous = url.lastPathComponent
        try await load(up == url ? url : up)
        // Select the directory we came from, like a file manager should.
        if up != url, entries.contains(where: { $0.name == previous }) { selection = [previous] }
    }

    /// ROOT: the volume's root; inside an archive first the archive's root.
    public func root() async throws {
        guard let url else { return }
        if let archive, !archive.inner.isEmpty { return try await load(archive.file) }
        let real = archive?.file ?? url
        try await load(VolumeInfo.of(real)?.url ?? URL(fileURLWithPath: "/"))
    }

    /// Sets the listing directly (used by tests and by fast in-memory updates).
    public func setListing(_ url: URL, entries: [Entry]) {
        self.url = url.standardizedFileURL
        archive = nil
        self.entries = sort.sorted(entries)
        selection = selection.intersection(Set(self.entries.map(\.id)))
    }

    // MARK: History (Buffers)

    /// The directory visited before the current one (CURRENT).
    public var previousDirectory: URL? { history.dropFirst().first }

    public func remember(_ url: URL) {
        history.removeAll { $0 == url }
        history.insert(url, at: 0)
        if history.count > historyLimit { history.removeLast(history.count - historyLimit) }
    }

    public func setHistory(_ urls: [URL]) {
        history = Array(urls.prefix(historyLimit))
    }

    // MARK: Selection

    public var selectedEntries: [Entry] { entries.filter { selection.contains($0.id) } }

    public func selectAll() { selection = Set(entries.map(\.id)) }
    public func selectNone() { selection = [] }
    public func toggleSelection() { selection = Set(entries.map(\.id)).subtracting(selection) }

    /// BYNAME: selects entries matching the pattern (added to the selection). Returns the count.
    @discardableResult
    public func select(matching pattern: String, filesOnly: Bool = false) -> Int {
        let p = Pattern(pattern)
        let hits = entries.filter { p.matches($0.name) && (!filesOnly || !$0.isFolder) }.map(\.id)
        selection.formUnion(hits)
        return hits.count
    }

    /// UPDATE: selects files that are missing in `other` or newer than there.
    @discardableResult
    public func selectUpdates(comparedTo other: [Entry]) -> Int {
        let byName = Dictionary(other.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        let hits = entries.filter { e in
            guard !e.isFolder else { return byName[e.name.lowercased()] == nil }
            guard let o = byName[e.name.lowercased()] else { return true }
            return e.sortDate.timeIntervalSince(o.sortDate) > 1 // FAT and network volumes round times
        }.map(\.id)
        selection = Set(hits)
        return hits.count
    }

    /// Applies a new config's pane settings.
    public func apply(_ settings: PaneSettings, showHidden: Bool, historyLimit: Int) {
        sort = settings.sortSpec
        self.showHidden = showHidden
        self.historyLimit = max(1, historyLimit)
        if history.count > self.historyLimit { history.removeLast(history.count - self.historyLimit) }
    }

    public func entry(named name: String) -> Entry? { entries.first { $0.name == name } }

    // MARK: Archives

    /// True while the pane shows the inside of an archive.
    public var isInArchive: Bool { archive != nil }

    /// A real directory for things that need one (Terminal, commands, DISK):
    /// inside an archive the directory that holds the archive.
    public var realDirectory: URL? { archive?.file.deletingLastPathComponent() ?? url }

    /// The path field: inside an archive with a trailing slash (`~/x.zip/docs/`).
    public var displayPath: String {
        guard let url else { return "" }
        return Format.path(url) + (archive != nil ? "/" : "")
    }

    /// Info text: the selection summary, or the volume when nothing is selected.
    public var infoText: String {
        let sel = selectedEntries
        guard !sel.isEmpty else {
            if let archive {
                return L10n.text("%@  %@, read-only", archive.file.lastPathComponent,
                                 Format.count(archive.tree.count, "item", "items"))
            }
            return url == nil ? L10n.text("No Directory") : Format.volume(volume)
        }
        let dirs = sel.filter(\.isFolder).count
        let files = sel.count - dirs
        let bytes = sel.compactMap { $0.isFolder ? nil : $0.size }.reduce(0, +)
        return Format.selection(dirs: dirs, files: files, bytes: files > 0 ? bytes : nil)
    }
}
