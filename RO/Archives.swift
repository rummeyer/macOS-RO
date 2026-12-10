import SwiftUI
import ROCore

/// Archives shown as folders (read-only): copying out of them, viewing the
/// files in them, and refusing everything that would change them.
extension AppModel {
    /// True, with "Archives are read-only" in the status bar, if a pane shows an archive.
    func refuseReadOnly(_ panes: Pane...) -> Bool {
        guard panes.contains(where: \.isInArchive) else { return false }
        workspace.status = String(ro: "Archives are read-only")
        return true
    }

    /// True, with the status message, if `directory` is an archive or inside one.
    func refuseReadOnly(directory: URL) -> Bool {
        guard ArchiveReader.isInsideArchive(directory) else { return false }
        workspace.status = String(ro: "Archives are read-only")
        return true
    }

    /// A new, empty temporary folder for extracted entries.
    nonisolated static func temporaryFolder(_ purpose: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RO-\(purpose)", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The paths inside the archive of entries shown in a pane.
    private func paths(_ entries: [Entry], in archive: ArchiveLocation) -> [String] {
        entries.map { archive.path(of: $0.url) ?? archive.path(of: $0.name) }
    }

    /// The pane's entries as files on disk: inside an archive they are extracted
    /// into a temporary folder first (for viewing, ACTION and commands); nil if
    /// that failed (the status bar says why).
    func extracted(_ entries: [Entry], from pane: Pane) async -> [Entry]? {
        guard let archive = pane.archive, !entries.isEmpty else { return entries }
        let paths = paths(entries, in: archive)
        let folder = Self.temporaryFolder("view")
        workspace.status = String(ro: "Extracting from \(archive.file.lastPathComponent)…")
        do {
            try await Task.detached { try ArchiveReader.extract(archive.file, paths: paths, to: folder) }.value
            workspace.status = ""
            return paths.map { DirectoryLoader.entry(for: folder.appendingPathComponent($0)) }
        } catch {
            workspace.status = Format.error(error)
            return nil
        }
    }

    /// COPY / COPY AS out of an archive: extracts the entries into a temporary
    /// folder and copies them from there with the normal copy (overwrite
    /// policy, progress, errors).
    func copyOutOfArchive(_ archive: ArchiveLocation, _ entries: [Entry], to directory: URL,
                          names: [URL: String] = [:]) {
        let paths = paths(entries, in: archive)
        let bytes = archive.tree.measure(paths).bytes
        let checkFit = config.copy.checkFit
        runOperation("COPY") { [weak self] ops in
            if checkFit, let self, await !self.fits(bytes: bytes, in: directory) {
                var r = FileOpResult(); r.cancelled = true; return r
            }
            var progress = FileOpProgress()
            progress.current = archive.file.lastPathComponent
            ops.handlers.progress(progress)
            let folder = Self.temporaryFolder("copy")
            defer { try? FileManager.default.removeItem(at: folder) }
            do {
                try await Task.detached { try ArchiveReader.extract(archive.file, paths: paths, to: folder) }.value
            } catch {
                var r = FileOpResult()
                r.failed = entries.count
                r.error = Format.error(error)
                return r
            }
            let urls = paths.map { folder.appendingPathComponent($0) }
            var renamed: [URL: String] = [:]
            for (e, u) in zip(entries, urls) { renamed[u] = names[e.url] }
            var r = await ops.copy(urls, to: directory, names: renamed)
            // The entries in the archive count as done, so they are deselected.
            let original = Dictionary(zip(urls.map(\.standardizedFileURL), entries.map(\.url)), uniquingKeysWith: { a, _ in a })
            r.completed = r.completed.compactMap { original[$0.standardizedFileURL] }
            return r
        }
    }

    /// INFO for entries inside an archive: what the listing knows about them.
    func archiveInfo(_ entries: [Entry], in archive: ArchiveLocation) {
        Task {
            for e in entries {
                let path = archive.path(of: e.url) ?? archive.path(of: e.name)
                let item = archive.tree.items[path]
                var rows: [(String, String)] = [
                    (String(ro: "Archive:"), Format.path(archive.file)),
                    (String(ro: "Where:"), "/" + (archive.inner.isEmpty ? "" : archive.inner + "/")),
                ]
                if item?.isDirectory == true {
                    let m = archive.tree.measure([path])
                    let files = Format.count(m.files, "file", "files"), folders = Format.count(max(0, m.dirs - 1), "folder", "folders")
                    rows.append((String(ro: "Size:"), String(ro: "\(Format.bytes(m.bytes)) in \(files), \(folders)")))
                } else {
                    let size = item?.size ?? 0
                    rows.append((String(ro: "Size:"), String(ro: "\(Format.bytes(size)) (\(size.formatted()) bytes)")))
                }
                if let d = item?.modified { rows.append((String(ro: "Modified:"), d.formatted(date: .abbreviated, time: .standard))) }
                if let link = item?.linkTarget { rows.append((String(ro: "Link to:"), link)) }
                if await choose(e.name, Self.table(rows), buttons: ["OK", "Stop"], cancel: 1) != 0 { break }
            }
        }
    }

    /// Quick Look follows the selection; inside an archive the files are extracted first.
    func followQuickLook(_ pane: Pane) {
        guard QuickLook.shared.isVisible else { return }
        let entries = pane.selectedEntries
        guard pane.isInArchive else { QuickLook.shared.update(entries.map(\.url)); return }
        let files = entries.filter { !$0.isFolder }
        guard !files.isEmpty else { return }
        Task {
            if let ex = await extracted(files, from: pane) { QuickLook.shared.update(ex.map(\.url)) }
        }
    }
}
