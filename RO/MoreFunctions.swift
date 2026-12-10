import SwiftUI
import UniformTypeIdentifiers
import ROCore

/// Selection, information and pane functions (PLAN.md §5, M5).
extension AppModel {
    func selectByName() {
        let pane = workspace.active
        Task {
            guard let pattern = await askText("Select by Name", String(ro: "Pattern, e.g. *.jpg, *.{md,txt}, #?.info:"),
                                              initial: lastPattern, ok: "Select") else { return }
            lastPattern = pattern
            let n = pane.select(matching: pattern)
            workspace.status = n == 1 ? String(ro: "1 entry matches \(pattern)") : String(ro: "\(n) entries match \(pattern)")
        }
    }

    func selectUpdates() {
        let n = workspace.active.selectUpdates(comparedTo: workspace.target.entries)
        workspace.status = n == 1 ? String(ro: "1 entry is new or newer than in the target")
            : String(ro: "\(n) entries are new or newer than in the target")
    }

    /// COMPARE: selects in both panes what differs (ROCore's `Compare`).
    func compare() {
        guard workspace.left.url != nil, workspace.right.url != nil else {
            workspace.status = String(ro: "No target directory"); return
        }
        let n = workspace.compare()
        workspace.status = n.left + n.right == 0 ? String(ro: "No differences")
            : String(ro: "\(n.left) differ left, \(n.right) right")
    }

    /// BYTES: counts the selection recursively.
    func bytes() {
        let pane = workspace.active
        let urls = pane.selectedEntries.map(\.url)
        guard requireSelection(urls) else { return }
        workspace.status = String(ro: "Counting…")
        Task {
            let m = await measure(pane.selectedEntries, in: pane)
            let files = Format.count(m.files, "file", "files"), dirs = Format.count(m.dirs, "dir", "dirs")
            workspace.status = String(ro: "\(files), \(dirs), \(Format.bytes(m.bytes)) (\(m.bytes.formatted()) bytes)")
        }
    }

    /// FIT: does the selection fit into the target volume?
    func fit() {
        let pane = workspace.active
        let selected = pane.selectedEntries
        guard requireSelection(selected) else { return }
        guard let target = workspace.target.realDirectory, let volume = VolumeInfo.of(target) else {
            workspace.status = String(ro: "No target directory"); return
        }
        workspace.status = String(ro: "Counting…")
        Task {
            let bytes = await measure(selected, in: pane).bytes
            let fits = bytes <= volume.available
            let size = Format.bytes(bytes), free = Format.bytes(volume.available)
            workspace.status = fits ? String(ro: "\(size) fits on \(volume.name) (\(free) free)")
                : String(ro: "\(size) does NOT fit on \(volume.name) (\(free) free)")
        }
    }

    /// Files, folders and bytes of entries, recursively; inside an archive from its listing.
    private func measure(_ entries: [Entry], in pane: Pane) async -> FileOperations.Totals {
        if let archive = pane.archive {
            return archive.tree.measure(entries.map { archive.path(of: $0.url) ?? archive.path(of: $0.name) })
        }
        let urls = entries.map(\.url)
        return await Task.detached { FileOperations.measure(urls) }.value
    }

    // MARK: Information

    func info() {
        let selected = workspace.active.selectedEntries
        guard requireSelection(selected) else { return }
        if let archive = workspace.active.archive { return archiveInfo(selected, in: archive) }
        Task {
            for e in selected {
                let text = await Task.detached { Self.infoText(e.url) }.value
                let answer = await choose(e.name, text, buttons: ["OK", "Show in Finder", "Stop"], cancel: 2)
                if answer == 1 { system.reveal([e.url]) }
                if answer == nil { break }
            }
        }
    }

    nonisolated static func infoText(_ url: URL) -> String {
        let keys: Set<URLResourceKey> = [.contentTypeKey, .creationDateKey, .contentModificationDateKey,
                                         .isDirectoryKey, .isPackageKey, .tagNamesKey, .isUserImmutableKey]
        let v = try? url.resourceValues(forKeys: keys)
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let m = FileOperations.measure([url])
        var rows: [(String, String)] = []
        rows.append((String(ro: "Where:"), Format.path(url.deletingLastPathComponent())))
        rows.append((String(ro: "Kind:"), "\(v?.contentType?.localizedDescription ?? "?") (\(v?.contentType?.identifier ?? "?"))"))
        let size = Format.bytes(m.bytes)
        if v?.isDirectory == true {
            let files = Format.count(m.files, "file", "files"), folders = Format.count(max(0, m.dirs - 1), "folder", "folders")
            rows.append((String(ro: "Size:"), String(ro: "\(size) in \(files), \(folders)")))
        } else {
            rows.append((String(ro: "Size:"), String(ro: "\(size) (\(m.bytes.formatted()) bytes)")))
        }
        if let c = v?.creationDate { rows.append((String(ro: "Created:"), c.formatted(date: .abbreviated, time: .standard))) }
        if let d = v?.contentModificationDate { rows.append((String(ro: "Modified:"), d.formatted(date: .abbreviated, time: .standard))) }
        let owner = attrs?[.ownerAccountName] as? String ?? "?"
        let group = attrs?[.groupOwnerAccountName] as? String ?? "?"
        let locked = v?.isUserImmutable == true ? "  " + String(ro: "locked") : ""
        rows.append((String(ro: "Access:"), "\(Permissions.of(url)?.string ?? "?")  \(owner):\(group)\(locked)"))
        if let tags = v?.tagNames, !tags.isEmpty { rows.append((String(ro: "Tags:"), tags.joined(separator: ", "))) }
        if let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) {
            rows.append((String(ro: "Link to:"), dest))
        }
        return table(rows)
    }

    /// Label/value lines with the values aligned (shown in a monospaced font).
    nonisolated static func table(_ rows: [(String, String)]) -> String {
        let width = (rows.map(\.0.count).max() ?? 0) + 2
        return rows.map { $0.0.padding(toLength: width, withPad: " ", startingAt: 0) + $0.1 }.joined(separator: "\n")
    }

    /// DISK: information about the active pane's volume.
    func disk() {
        guard let url = workspace.active.realDirectory else { return }
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeLocalizedFormatDescriptionKey, .volumeTotalCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey, .volumeIsRemovableKey,
                                         .volumeIsInternalKey, .volumeURLKey, .volumeIsReadOnlyKey]
        let v = try? url.resourceValues(forKeys: keys)
        let total = Int64(v?.volumeTotalCapacity ?? 0)
        let free = v?.volumeAvailableCapacityForImportantUsage ?? 0
        let percent = total > 0 ? Int(Double(total - free) / Double(total) * 100) : 0
        var type = v?.volumeIsInternal == true ? String(ro: "internal") : String(ro: "external")
        if v?.volumeIsRemovable == true { type += ", " + String(ro: "removable") }
        if v?.volumeIsReadOnly == true { type += ", " + String(ro: "read-only") }
        let text = Self.table([
            (String(ro: "Mounted at:"), v?.volume?.path ?? "?"),
            (String(ro: "Format:"), v?.volumeLocalizedFormatDescription ?? "?"),
            (String(ro: "Capacity:"), Format.bytes(total)),
            (String(ro: "Free:"), Format.bytes(free)),
            (String(ro: "Used:"), "\(Format.bytes(max(0, total - free))) (\(percent)%)"),
            (String(ro: "Type:"), type),
        ])
        Task { _ = await choose(v?.volumeName ?? "Volume", text, buttons: ["OK"]) }
    }

    // MARK: Attributes

    /// PROTECT: POSIX permissions and the Finder's locked flag.
    func protect() {
        let pane = workspace.active
        let selected = pane.selectedEntries
        guard requireSelection(selected) else { return }
        Task {
            for e in selected {
                let prompt = Prompt(title: "Protect", message: String(ro: "Permissions for \(e.name) (rwxr-xr-x or 755):"),
                                    kind: .text(placeholder: "rw-r--r--"), buttons: ["Set", "Cancel"], cancelIndex: 1,
                                    text: Permissions.of(e.url)?.string ?? "")
                prompt.toggleLabel = "Locked"
                prompt.toggle = FileOperations.isLocked(e.url)
                guard case .text(let text) = await ask(prompt) else { break }
                guard let p = Permissions(text) else { workspace.status = String(ro: "Invalid permissions: \(text)"); continue }
                do {
                    let wasLocked = FileOperations.isLocked(e.url)
                    if wasLocked { try FileOperations.setLocked(false, e.url) }
                    try FileOperations.setPermissions(p, of: e.url)
                    if prompt.toggle { try FileOperations.setLocked(true, e.url) }
                } catch {
                    workspace.status = Format.error(error)
                }
            }
            await workspace.perform { try await pane.reload() }
        }
    }

    /// TAGS (RO's NOTE): Finder tags of the selection.
    func editTags() {
        let pane = workspace.active
        let selected = pane.selectedEntries
        guard requireSelection(selected) else { return }
        Task {
            let current = FileOperations.tags(of: selected[0].url).joined(separator: ", ")
            let what = selected.count == 1 ? selected[0].name : Format.count(selected.count, "item", "items")
            guard let text = await askText("Tags", String(ro: "Finder tags for \(what), separated by commas:"),
                                           initial: current, ok: "Set") else { return }
            let tags = FileOperations.parseTags(text)
            for e in selected {
                do { try FileOperations.setTags(tags, of: e.url) } catch { workspace.status = Format.error(error) }
            }
            await workspace.perform { try await pane.reload() }
        }
    }

    // MARK: Panes

    func swapPanes() { Task { await workspace.perform { try await workspace.swapDirectories() } } }
    func copyPaneToTarget() { Task { await workspace.perform { try await workspace.copyDirectoryToTarget() } } }

    /// LFOLD: hides the inactive pane, or shows it again.
    func toggleFold() {
        folded = folded == nil ? workspace.activeSide.other : nil
        focusActivePane()
    }

    func current() {
        guard let prev = workspace.active.previousDirectory else { workspace.status = String(ro: "No previous directory"); return }
        go(workspace.activeSide, to: prev)
    }

    /// Hot dir n (0-based): ⌘1–⌘5 left and ⌘6–⌘0 right in normal mode, else the active pane.
    func hotDir(_ index: Int) {
        guard index < config.hotDirs.count, let url = PathResolver.resolve(config.hotDirs[index], relativeTo: nil) else {
            workspace.status = String(ro: "Hot dir \(index + 1) is not set")
            return
        }
        let side: Side = config.general.hotDirs == .active ? workspace.activeSide : (index < 5 ? .left : .right)
        activate(side)
        go(side, to: url)
        focusActivePane()
    }

    /// Items from the Dock icon or the Finder: folders are loaded into the
    /// active pane, files get their filetype action (RO's AppIcon). `ro://` links
    /// are scripting requests (`openScriptURL`).
    func openExternal(_ all: [URL]) {
        let links = all.filter { $0.scheme?.lowercased() == ScriptURLRequest.scheme }
        links.forEach(openScriptURL)
        let urls = all.filter(\.isFileURL)
        guard !urls.isEmpty else { return }
        let side = workspace.activeSide
        let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]))
            .map { $0.isDirectory == true && $0.isPackage != true } ?? false }
        let files = urls.filter { !folders.contains($0) }
        if let first = folders.first {
            Task {
                // Wait for the start directories, so they don't replace this one.
                await startup?.value
                await load(side, first)
            }
        }
        let entries = files.map { DirectoryLoader.entry(for: $0) }
        if !entries.isEmpty { action(entries) }
        system.activate()
    }

    func help() {
        guard let url = Bundle.main.url(forResource: "Manual", withExtension: "md") else { return }
        system.openWith([url], URL(fileURLWithPath: "/System/Applications/TextEdit.app"))
    }
}

extension KeyCombo {
    /// SwiftUI shortcut for menu items.
    var shortcut: KeyboardShortcut? {
        var mods: EventModifiers = []
        if command { mods.insert(.command) }
        if shift { mods.insert(.shift) }
        if option { mods.insert(.option) }
        if control { mods.insert(.control) }
        let k: KeyEquivalent
        switch key {
        case "space": k = .space
        case "tab": k = .tab
        case "return", "enter": k = .return
        case "escape", "esc": k = .escape
        case "delete": k = .delete
        case "up": k = .upArrow
        case "down": k = .downArrow
        case "left": k = .leftArrow
        case "right": k = .rightArrow
        case "home": k = .home
        case "end": k = .end
        case "pageup": k = .pageUp
        case "pagedown": k = .pageDown
        default:
            if key.count > 1, key.hasPrefix("f"), let n = Int(key.dropFirst()), (1...20).contains(n),
               let scalar = UnicodeScalar(0xF704 + n - 1) {
                k = KeyEquivalent(Character(scalar))
            } else if let c = key.first {
                k = KeyEquivalent(c)
            } else { return nil }
        }
        return KeyboardShortcut(k, modifiers: mods)
    }
}
