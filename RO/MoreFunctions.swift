import SwiftUI
import UniformTypeIdentifiers
import ROCore

/// Selection, information and pane functions (PLAN.md §5, M5).
extension AppModel {
    func selectByName() {
        let pane = workspace.active
        Task {
            guard let pattern = await askText("Select by Name", "Pattern, e.g. *.jpg, *.{md,txt}, #?.info:",
                                              initial: lastPattern, ok: "Select") else { return }
            lastPattern = pattern
            let n = pane.select(matching: pattern)
            workspace.status = "\(n) entries match \(pattern)"
        }
    }

    func selectUpdates() {
        let n = workspace.active.selectUpdates(comparedTo: workspace.target.entries)
        workspace.status = "\(n) entries are new or newer than in the target"
    }

    /// BYTES: counts the selection recursively.
    func bytes() {
        let urls = workspace.active.selectedEntries.map(\.url)
        guard !urls.isEmpty else { workspace.status = "Nothing selected"; return }
        workspace.status = "Counting…"
        Task {
            let m = await Task.detached { FileOperations.measure(urls) }.value
            workspace.status = "\(m.files) files, \(m.dirs) dirs, \(Format.bytes(m.bytes)) (\(m.bytes.formatted()) bytes)"
        }
    }

    /// FIT: does the selection fit into the target volume?
    func fit() {
        let urls = workspace.active.selectedEntries.map(\.url)
        guard !urls.isEmpty else { workspace.status = "Nothing selected"; return }
        guard let target = workspace.target.url, let volume = VolumeInfo.of(target) else {
            workspace.status = "No target directory"; return
        }
        workspace.status = "Counting…"
        Task {
            let bytes = await Task.detached { FileOperations.measure(urls).bytes }.value
            let fits = bytes <= volume.available
            workspace.status = "\(Format.bytes(bytes)) \(fits ? "fits" : "does NOT fit") on \(volume.name) "
                + "(\(Format.bytes(volume.available)) free)"
        }
    }

    // MARK: Information

    func info() {
        let selected = workspace.active.selectedEntries
        guard !selected.isEmpty else { workspace.status = "Nothing selected"; return }
        Task {
            for e in selected {
                let text = await Task.detached { Self.infoText(e.url) }.value
                let answer = await choose(e.name, text, buttons: ["OK", "Show in Finder", "Stop"], cancel: 2)
                if answer == 1 { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }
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
        var lines: [String] = []
        lines.append("Where:     \(Format.path(url.deletingLastPathComponent()))")
        lines.append("Kind:      \(v?.contentType?.localizedDescription ?? "?") (\(v?.contentType?.identifier ?? "?"))")
        if v?.isDirectory == true {
            lines.append("Size:      \(Format.bytes(m.bytes)) in \(m.files) files, \(max(0, m.dirs - 1)) folders")
        } else {
            lines.append("Size:      \(Format.bytes(m.bytes)) (\(m.bytes.formatted()) bytes)")
        }
        if let c = v?.creationDate { lines.append("Created:   \(c.formatted(date: .abbreviated, time: .standard))") }
        if let d = v?.contentModificationDate { lines.append("Modified:  \(d.formatted(date: .abbreviated, time: .standard))") }
        let owner = attrs?[.ownerAccountName] as? String ?? "?"
        let group = attrs?[.groupOwnerAccountName] as? String ?? "?"
        lines.append("Access:    \(Permissions.of(url)?.string ?? "?")  \(owner):\(group)\(v?.isUserImmutable == true ? "  locked" : "")")
        if let tags = v?.tagNames, !tags.isEmpty { lines.append("Tags:      \(tags.joined(separator: ", "))") }
        if let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) {
            lines.append("Link to:   \(dest)")
        }
        return lines.joined(separator: "\n")
    }

    /// DISK: information about the active pane's volume.
    func disk() {
        guard let url = workspace.active.url else { return }
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeLocalizedFormatDescriptionKey, .volumeTotalCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey, .volumeIsRemovableKey,
                                         .volumeIsInternalKey, .volumeURLKey, .volumeIsReadOnlyKey]
        let v = try? url.resourceValues(forKeys: keys)
        let total = Int64(v?.volumeTotalCapacity ?? 0)
        let free = v?.volumeAvailableCapacityForImportantUsage ?? 0
        let text = """
            Mounted at: \(v?.volume?.path ?? "?")
            Format:     \(v?.volumeLocalizedFormatDescription ?? "?")
            Capacity:   \(Format.bytes(total))
            Free:       \(Format.bytes(free))
            Used:       \(Format.bytes(max(0, total - free))) (\(total > 0 ? Int(Double(total - free) / Double(total) * 100) : 0)%)
            Type:       \(v?.volumeIsInternal == true ? "internal" : "external")\(v?.volumeIsRemovable == true ? ", removable" : "")\(v?.volumeIsReadOnly == true ? ", read-only" : "")
            """
        Task { _ = await choose(v?.volumeName ?? "Volume", text, buttons: ["OK"]) }
    }

    // MARK: Attributes

    /// PROTECT: POSIX permissions and the Finder's locked flag.
    func protect() {
        let pane = workspace.active
        let selected = pane.selectedEntries
        guard !selected.isEmpty else { workspace.status = "Nothing selected"; return }
        Task {
            for e in selected {
                let prompt = Prompt(title: "Protect", message: "Permissions for \(e.name) (rwxr-xr-x or 755):",
                                    kind: .text(placeholder: "rw-r--r--"), buttons: ["Set", "Cancel"], cancelIndex: 1,
                                    text: Permissions.of(e.url)?.string ?? "")
                prompt.toggleLabel = "Locked"
                prompt.toggle = FileOperations.isLocked(e.url)
                guard case .text(let text) = await ask(prompt) else { break }
                guard let p = Permissions(text) else { workspace.status = "Invalid permissions: \(text)"; continue }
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
        guard !selected.isEmpty else { workspace.status = "Nothing selected"; return }
        Task {
            let current = FileOperations.tags(of: selected[0].url).joined(separator: ", ")
            let what = selected.count == 1 ? selected[0].name : "\(selected.count) items"
            guard let text = await askText("Tags", "Finder tags for \(what), separated by commas:",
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
        guard let prev = workspace.active.previousDirectory else { workspace.status = "No previous directory"; return }
        go(workspace.activeSide, to: prev)
    }

    /// Hot dir n (0-based): ⌘1–⌘5 left and ⌘6–⌘0 right in normal mode, else the active pane.
    func hotDir(_ index: Int) {
        guard index < config.hotDirs.count, let url = PathResolver.resolve(config.hotDirs[index], relativeTo: nil) else {
            workspace.status = "Hot dir \(index + 1) is not set"
            return
        }
        let side: Side = config.general.hotDirs == .active ? workspace.activeSide : (index < 5 ? .left : .right)
        activate(side)
        go(side, to: url)
        focusActivePane()
    }

    /// Items from the Dock icon or the Finder: folders are loaded into the
    /// active pane, files get their filetype action (RO's AppIcon).
    func openExternal(_ urls: [URL]) {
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
        NSApp.activate()
    }

    func help() {
        guard let url = Bundle.main.url(forResource: "Manual", withExtension: "md") else { return }
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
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
