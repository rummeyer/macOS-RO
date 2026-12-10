import SwiftUI
import ROCore

/// Output of shell commands (RO's output window).
@MainActor @Observable
final class OutputLog {
    var text = ""
    var running = 0

    func append(_ s: String) {
        text += s
        // Keep the log from growing without bound.
        if text.count > 400_000 { text = String(text.suffix(300_000)) }
    }

    func clear() { text = "" }
}

extension AppModel {
    var commandContext: CommandContext {
        // Inside an archive the folder that holds it: commands need a real directory.
        CommandContext(source: workspace.active.realDirectory, target: workspace.target.realDirectory)
    }

    /// Runs a button/menu command on the selection of the active pane.
    /// - Returns: the running command; its value is the first failure's status (0 if all
    ///   succeeded) with the output of all runs, nil if a requester was cancelled.
    ///   Nil if nothing is selected for a per-file command.
    @discardableResult
    func runCommand(_ command: String, files explicit: [URL]? = nil, forceOutput: Bool = false) -> Task<CommandResult?, Never>? {
        let template = CommandTemplate(command)
        let sourceSide = workspace.activeSide
        let source = workspace.active
        let ctx = commandContext
        let selected = explicit ?? source.selectedEntries.map(\.url)
        if template.isPerFile && !requireSelection(selected) { return nil }
        // Files inside an archive are extracted first; the command gets the copies.
        if explicit == nil, template.isPerFile, source.isInArchive {
            let entries = source.selectedEntries
            return Task {
                guard let files = await extracted(entries, from: source) else { return nil }
                return await runCommand(command, files: files.map(\.url), forceOutput: forceOutput)?.value
            }
        }
        return Task {
            var once: String?
            if template.asksOnce {
                guard let s = await askText("Command", String(ro: "Enter a string for:\n\(command)")) else { return nil }
                once = s
            }
            var runs: [(cmd: String, file: URL?)] = []
            for file in template.isPerFile ? selected.map(Optional.some) : [nil] {
                var perFile: String?
                if template.asksPerFile {
                    let message = file.map { String(ro: "Enter a string for \($0.lastPathComponent):\n\(command)") }
                        ?? String(ro: "Enter a string:\n\(command)")
                    guard let s = await askText("Command", message) else { return nil }
                    perFile = s
                }
                runs.append((template.expand(ctx, file: file, perFile: perFile, once: once), file))
            }
            return await execute(runs, template: template, workingDirectory: template.workingDirectory(ctx),
                                 forceOutput: forceOutput, sourceSide: sourceSide)
        }
    }

    private func execute(_ runs: [(cmd: String, file: URL?)], template: CommandTemplate, workingDirectory: URL?,
                         forceOutput: Bool, sourceSide: Side) async -> CommandResult {
        let mode = config.general.output
        let show = forceOutput || template.flags.contains(.waitOutput) || mode == .on
        if show { showOutput() }
        output.running += 1
        defer { output.running -= 1 }
        var processed: [URL] = []
        var failure: CommandResult?
        var allOutput = ""
        for run in runs {
            workspace.status = String(ro: "Running: \(run.cmd)")
            if mode != .off || show { output.append("$ \(run.cmd)\n") }
            let log = output
            let autoShow = mode == .auto && !show
            let result = await CommandRunner.run(run.cmd, in: workingDirectory) { text in
                Task { @MainActor [weak self] in
                    log.append(text)
                    if autoShow { self?.showOutput() }
                }
            }
            allOutput += result.output
            if !result.succeeded {
                failure = result
                if mode != .off || show { output.append("[exit \(result.status)]\n") }
                if !template.flags.contains(.noBreak) { break }
            } else if let f = run.file {
                processed.append(f)
            }
        }
        if let failure {
            let detail = failure.output.split(separator: "\n").last.map(String.init) ?? ""
            workspace.status = String(ro: "Command failed (exit \(Int(failure.status)))") + (detail.isEmpty ? "" : ": \(detail)")
        } else {
            workspace.status = runs.count == 1 ? String(ro: "Done: \(runs[0].cmd)") : String(ro: "Done: \(runs.count) commands")
        }
        if !template.flags.contains(.keepSelection) {
            let names = Set(processed.map(\.lastPathComponent))
            workspace.pane(sourceSide).selection.subtract(names)
        }
        if template.flags.contains(.reloadSource) { reload(sourceSide) }
        if template.flags.contains(.reloadTarget) { reload(sourceSide.other) }
        notifyCompleted()
        return CommandResult(status: failure?.status ?? 0, output: allOutput)
    }

    /// Opens the output window without taking the keyboard away from the lists.
    func showOutput() {
        if NSApp.windows.contains(where: { $0.identifier?.rawValue.hasPrefix("output") == true && $0.isVisible }) { return }
        let previous = NSApp.keyWindow
        openWindowAction?(id: "output")
        DispatchQueue.main.async { previous?.makeKeyAndOrderFront(nil) }
    }

    // MARK: Filetypes

    /// ACTION / double-click on files: the configured filetype command.
    func action(_ files: [Entry]) {
        let pane = workspace.active
        if let archive = pane.archive, files.contains(where: { archive.path(of: $0.url) != nil }) {
            let inside = files.filter { !$0.isFolder }
            Task {
                guard let copies = await extracted(inside, from: pane) else { return }
                runActions(copies)
            }
            return
        }
        runActions(files)
    }

    private func runActions(_ files: [Entry]) {
        let matcher = FileTypeMatcher(config)
        for e in files {
            if e.isFolder { continue }
            if e.isPackage { system.open(e.url); continue }
            let match = matcher.match(e.url)
            runCommand(match.command, files: [e.url])
        }
    }

    /// LISTARC (list) and UNARC (extract) for the selected archives.
    func archive(extract: Bool) {
        let matcher = FileTypeMatcher(config)
        let pane = workspace.active
        let selected = pane.selectedEntries.filter { !$0.isFolder }
        guard requireSelection(selected) else { return }
        if pane.isInArchive {
            // An archive inside the archive: work on an extracted copy.
            Task {
                guard let copies = await extracted(selected, from: pane) else { return }
                archive(copies, extract: extract)
            }
            return
        }
        archive(selected, extract: extract)
    }

    private func archive(_ selected: [Entry], extract: Bool) {
        let matcher = FileTypeMatcher(config)
        var unknown: [String] = []
        for e in selected {
            guard let type = matcher.archive(e.url) else { unknown.append(e.name); continue }
            runCommand(extract ? type.extract : type.list, files: [e.url], forceOutput: !extract)
        }
        if !unknown.isEmpty { workspace.status = String(ro: "Not an archive: \(unknown.joined(separator: ", "))") }
    }

    // MARK: macOS extras

    func openTerminal() {
        guard let dir = workspace.active.realDirectory else { return }
        let app = config.general.terminal
        Task {
            let r = await system.terminal(app, dir)
            if !r.succeeded { workspace.status = String(ro: "Cannot open \(app): \(r.output)") }
        }
    }

    func reveal() {
        let selected = workspace.active.selectedEntries.map(\.url)
        if let archive = workspace.active.archive {
            system.reveal([archive.file])
        } else if !selected.isEmpty {
            system.reveal(selected)
        } else if let dir = workspace.active.url {
            system.reveal([dir])
        }
    }

    func quickLook() {
        let pane = workspace.active
        guard pane.isInArchive else { system.quickLook(pane.selectedEntries.map(\.url)); return }
        let files = pane.selectedEntries.filter { !$0.isFolder }
        guard !files.isEmpty else { system.quickLook([]); return }
        Task {
            guard let copies = await extracted(files, from: pane) else { return }
            system.quickLook(copies.map(\.url))
        }
    }
}

/// RO's output window.
struct OutputWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    Text(model.output.text.isEmpty ? String(localized: "No output.") : model.output.text)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                    Color.clear.frame(height: 1).id("end")
                }
                .onChange(of: model.output.text) { proxy.scrollTo("end", anchor: .bottom) }
            }
            Divider()
            HStack {
                if model.output.running > 0 { ProgressView().controlSize(.small); Text("Running…") }
                Spacer()
                Button("Clear") { model.output.clear() }
            }
            .padding(8)
        }
        .frame(minWidth: 480, minHeight: 240)
    }
}
