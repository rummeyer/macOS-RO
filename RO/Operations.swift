import SwiftUI
import ROCore

/// A file operation in progress (RO's progress window).
@MainActor @Observable
final class RunningOperation: Identifiable {
    let id = UUID()
    let title: String
    var progress = FileOpProgress()
    var inBackground = false
    @ObservationIgnored var task: Task<Void, Never>?

    init(title: String) { self.title = title }

    func cancel() { task?.cancel() }
}

extension AppModel {
    /// False, with "Nothing selected" in the status bar, if `entries` is empty.
    func requireSelection(_ entries: some Collection) -> Bool {
        if entries.isEmpty { workspace.status = String(ro: "Nothing selected") }
        return !entries.isEmpty
    }
}

extension AppModel {
    // MARK: Running

    /// Runs one file operation at a time; later ones wait for earlier ones.
    func runOperation(_ title: String,
                      reload sides: [Side] = Side.allCases,
                      toTrash: Bool? = nil,
                      _ body: @escaping @MainActor (FileOperations) async -> FileOpResult) {
        let previous = operationChain
        let op = RunningOperation(title: title)
        let task = Task { @MainActor in
            await previous?.value
            operations.append(op)
            let ops = makeFileOperations(for: op, toTrash: toTrash)
            let result = await body(ops)
            operations.removeAll { $0 === op }
            finish(title, result, reload: sides)
        }
        op.task = task
        operationChain = task
    }

    func makeFileOperations(for op: RunningOperation, toTrash: Bool? = nil) -> FileOperations {
        var options = FileOpOptions(config)
        if let toTrash { options.toTrash = toTrash }
        let handlers = FileOpHandlers(
            progress: { p in Task { @MainActor in op.progress = p } },
            conflict: { [weak self] c in await self?.askConflict(c) ?? .abort },
            error: { [weak self] f in await self?.askError(f) ?? .abort })
        if let trash { return FileOperations(options: options, handlers: handlers, trash: trash) }
        return FileOperations(options: options, handlers: handlers)
    }

    private func finish(_ title: String, _ result: FileOpResult, reload sides: [Side]) {
        workspace.status = "\(title): \(result.summary)"
        // Deselect what was processed, like RO.
        let done = Set(result.completed.map { $0.standardizedFileURL })
        for side in Side.allCases {
            let pane = workspace.pane(side)
            pane.selection = pane.selection.filter { name in
                guard let url = pane.url?.appendingPathComponent(name).standardizedFileURL else { return true }
                return !done.contains(url)
            }
        }
        for side in sides { reload(side) }
        notifyCompleted()
    }

    func notifyCompleted() {
        guard !system.isActive() else { return }
        switch config.general.completed {
        case .quiet: break
        case .flash: system.requestAttention(.informationalRequest)
        case .popup: system.requestAttention(.criticalRequest)
        }
    }

    private func askConflict(_ c: Conflict) async -> ConflictDecision {
        func describe(_ date: Date?, _ size: Int64) -> String {
            "\(Format.bytes(size)), \(date?.formatted(date: .abbreviated, time: .shortened) ?? "?")"
        }
        let existing = describe(c.destinationDate, c.destinationSize), new = describe(c.sourceDate, c.sourceSize)
        let message = String(ro: "\(Format.path(c.destination)) already exists.\n\nExisting: \(existing)\nNew:      \(new)")
        let answer = await choose(String(ro: "Replace \(c.destination.lastPathComponent)?"), message,
                                  buttons: ["Replace", "Skip", "Replace All", "Skip All", "Abort"], cancel: 4)
        switch answer {
        case 0: return .replace
        case 1: return .skip
        case 2: return .replaceAll
        case 3: return .skipAll
        default: return .abort
        }
    }

    private func askError(_ f: FileOpFailure) async -> ErrorDecision {
        let answer = await choose("Error", "\(f.message)\n\n\(Format.path(f.url))",
                                  buttons: ["Skip", "Retry", "Abort"], cancel: 2)
        switch answer {
        case 0: return .skip
        case 1: return .retry
        default: return .abort
        }
    }

    // MARK: Copy / move / delete

    /// Copies or moves URLs into a directory (COPY, MOVE, drag & drop).
    func transfer(_ urls: [URL], to directory: URL, move: Bool, names: [URL: String] = [:]) {
        guard !urls.isEmpty, !refuseReadOnly(directory: directory) else { return }
        let title = move ? "MOVE" : "COPY"
        let checkFit = config.copy.checkFit && !move
        runOperation(title) { [weak self] ops in
            if checkFit, let self, await !self.fits(urls, in: directory) { var r = FileOpResult(); r.cancelled = true; return r }
            return move ? await ops.move(urls, to: directory, names: names)
                        : await ops.copy(urls, to: directory, names: names)
        }
    }

    /// CHECKFIT: asks before copying more than fits on the target volume.
    func fits(_ urls: [URL], in directory: URL) async -> Bool {
        let bytes = await Task.detached { FileOperations.measure(urls).bytes }.value
        return await fits(bytes: bytes, in: directory)
    }

    func fits(bytes: Int64, in directory: URL) async -> Bool {
        guard let volume = VolumeInfo.of(directory), bytes > volume.available else { return true }
        return await confirm("Not enough space",
                             String(ro: "\(Format.bytes(bytes)) to copy, \(Format.bytes(volume.available)) free on \(volume.name)."),
                             ok: "Copy Anyway")
    }

    func copySelection(move: Bool, askNames: Bool) {
        let source = workspace.active
        let selected = source.selectedEntries
        guard requireSelection(selected) else { return }
        // Out of an archive copies (extracts); nothing goes into one.
        if move && refuseReadOnly(source) { return }
        guard let target = workspace.target.url else { workspace.status = String(ro: "No target directory"); return }
        if refuseReadOnly(workspace.target) { return }
        let archive = source.archive
        Task {
            var names: [URL: String] = [:]
            if askNames {
                for e in selected {
                    guard let name = await askText(move ? "Move As" : "Copy As",
                                                   String(ro: "New name for \(e.name):"), initial: e.name, ok: move ? "Move" : "Copy")
                    else { return }
                    names[e.url] = name
                }
            }
            if let archive {
                copyOutOfArchive(archive, selected, to: target, names: names)
            } else {
                transfer(selected.map(\.url), to: target, move: move, names: names)
            }
        }
    }

    /// - Parameter permanently: ⌥ was held (from the key event); nil = ask the keyboard now.
    func deleteSelection(permanently: Bool? = nil) {
        let selected = workspace.active.selectedEntries
        guard requireSelection(selected), !refuseReadOnly(workspace.active) else { return }
        // ⌥ deletes for real instead of moving to the Trash.
        let forReal = (permanently ?? NSEvent.modifierFlags.contains(.option)) || !config.delete.toTrash
        Task {
            let what = selected.count == 1 ? String(ro: "“\(selected[0].name)”") : Format.count(selected.count, "item", "items")
            if forReal {
                guard await confirm(String(ro: "Delete \(what) permanently?"), String(ro: "This cannot be undone."),
                                    ok: "Delete") else { return }
            } else if config.delete.verify {
                guard await confirm(String(ro: "Move \(what) to the Trash?"), ok: "Move to Trash") else { return }
            }
            let urls = selected.map(\.url)
            runOperation(forReal ? "DELETE" : "TRASH", toTrash: !forReal) { ops in await ops.delete(urls) }
        }
    }

    // MARK: Small operations

    func renameSelection() {
        let pane = workspace.active
        let selected = pane.selectedEntries
        guard requireSelection(selected) else { return }
        Task {
            if selected.count > 1, let dir = pane.url {
                switch await askRenamePattern(selected.map(\.name), in: dir) {
                case .pattern(let source, let target):
                    await renameWithPattern(selected.map(\.name), in: dir, source: source, target: target, pane: pane)
                    return
                case .button(1): break   // One by One
                default: return
                }
            }
            var renamed: [String] = []
            for e in selected {
                guard let name = await askText("Rename", String(ro: "New name for \(e.name):"), initial: e.name, ok: "Rename") else { break }
                if name == e.name { continue }
                do {
                    renamed.append(try FileOperations.rename(e.url, to: name).lastPathComponent)
                } catch {
                    workspace.status = Format.error(error)
                }
            }
            await workspace.perform { try await pane.reload() }
            if !renamed.isEmpty { pane.selection = Set(renamed) }
        }
    }

    /// The pattern pair for renaming several entries, with a live preview.
    private func askRenamePattern(_ names: [String], in dir: URL) async -> Prompt.Answer {
        let prompt = Prompt(title: "Rename",
                            message: String(ro: "Rename \(names.count) entries with a pattern. #? and * stand for any text, ? for one character; in the target they take the matched parts, in order."),
                            kind: .renamePattern(names: names, existing: directoryNames(dir, or: names)),
                            buttons: ["Rename", "One by One", "Cancel"], cancelIndex: 2, text: "#?")
        prompt.target = "#?"
        return await ask(prompt)
    }

    /// Every name in `dir`, hidden ones included (the pane may not list them).
    private func directoryNames(_ dir: URL, or fallback: [String]) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? fallback)
    }

    /// RENAME with a pattern pair: checks the new names against the directory as
    /// it is now and renames in an order (or via temporary names) that never
    /// overwrites anything. All or nothing.
    func renameWithPattern(_ names: [String], in dir: URL, source: String, target: String, pane: Pane) async {
        do {
            let pattern = try RenamePattern(source: source, target: target)
            let existing = directoryNames(dir, or: names)
            let preview = RenamePreview(names: names, pattern: pattern, existing: existing)
            if let bad = preview.items.first(where: { $0.problem != nil }), let problem = bad.problem {
                workspace.status = "\(bad.newName ?? bad.name): \(problem.message)"
                return
            }
            guard preview.canRename else { workspace.status = String(ro: "Nothing to rename"); return }
            let steps = try RenamePlan.steps(preview.renames, existing: existing)
            let urls = try FileOperations.rename(steps, in: dir)
            var result = FileOpResult()
            result.done = urls.count
            workspace.status = "RENAME: \(result.summary)"
            await workspace.perform { try await pane.reload() }
            pane.selection = Set(urls.map(\.lastPathComponent))
        } catch {
            workspace.status = Format.error(error)
            await workspace.perform { try await pane.reload() }
        }
    }

    func makeDirectory(load: Bool) {
        let side = workspace.activeSide
        let pane = workspace.active
        guard let dir = pane.url else { return }
        Task {
            guard let name = await askText("New Directory", String(ro: "Name of the new directory in \(Format.path(dir)):"),
                                           initial: String(ro: "New Folder"), ok: "Create") else { return }
            do {
                let url = try FileOperations.makeDirectory(named: name, in: dir)
                if load { await self.load(side, url) } else {
                    await workspace.perform { try await pane.reload() }
                    pane.selection = [url.lastPathComponent]
                }
            } catch {
                workspace.status = Format.error(error)
            }
        }
    }

    func duplicateSelection() {
        let urls = workspace.active.selectedEntries.map(\.url)
        guard requireSelection(urls) else { return }
        runOperation("DUP", reload: [workspace.activeSide]) { ops in await ops.duplicate(urls) }
    }

    /// TOUCH: sets the date of the selection to now, or creates a new empty file.
    func touch() {
        let pane = workspace.active
        guard let dir = pane.url else { return }
        let selected = pane.selectedEntries
        Task {
            if selected.isEmpty {
                guard let name = await askText("Touch", String(ro: "Name of the new file:"), initial: String(ro: "untitled.txt"),
                                               ok: "Create") else { return }
                do { try FileOperations.touch(dir.appendingPathComponent(name)) } catch { workspace.status = Format.error(error) }
                await workspace.perform { try await pane.reload() }
                pane.selection = [name]
            } else {
                for e in selected {
                    do { try FileOperations.touch(e.url) } catch { workspace.status = Format.error(error) }
                }
                await workspace.perform { try await pane.reload() }
            }
        }
    }

    /// SETDATE: asks for a date and sets it on the selection.
    /// The date on disk: the listing can be older than a change by another app.
    private func currentDate(of entry: Entry) -> Date {
        (try? entry.url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            ?? entry.modified ?? Date()
    }

    func setDate() {
        let pane = workspace.active
        let selected = pane.selectedEntries
        guard requireSelection(selected) else { return }
        Task {
            let what = selected.count == 1 ? selected[0].name : Format.count(selected.count, "item", "items")
            guard let date = await askDate("Set Date", String(ro: "Modification date for \(what):"),
                                           initial: currentDate(of: selected[0])) else { return }
            for e in selected {
                do { try FileOperations.touch(e.url, date: date) } catch { workspace.status = Format.error(error) }
            }
            await workspace.perform { try await pane.reload() }
        }
    }
}

/// RO's progress window: current file, bar, Cancel and "Continue in Background".
struct ProgressPanel: View {
    let operation: RunningOperation
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(operation.title).font(.headline)
            Text(operation.progress.current.isEmpty ? String(ro: "Preparing…") : operation.progress.current)
                .lineLimit(1).truncationMode(.middle)
                .font(.callout)
            ProgressView(value: operation.progress.fraction)
            Text(Self.detail(operation.progress)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            HStack {
                Button("Continue in Background") { operation.inBackground = true }
                Spacer()
                Button("Cancel", role: .cancel) { operation.cancel() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .shadow(radius: 20)
    }

    /// "3 of 10 items · 1 MB of 4 MB".
    static func detail(_ p: FileOpProgress) -> String {
        var s = String(ro: "\(p.doneFiles) of \(p.totalFiles) items")
        if p.totalBytes > 0 { s += " · " + String(ro: "\(Format.bytes(p.doneBytes)) of \(Format.bytes(p.totalBytes))") }
        return s
    }
}

/// Small indicator in the status bar for operations running in the background.
struct BackgroundActivity: View {
    let operation: RunningOperation

    var body: some View {
        Button {
            operation.inBackground = false
        } label: {
            HStack(spacing: 6) {
                ProgressView(value: operation.progress.fraction).frame(width: 60)
                Text(operation.title)
            }
        }
        .buttonStyle(.plain)
        .help("Show progress")
    }
}
