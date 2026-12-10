import Foundation

public struct CommandResult: Sendable, Equatable {
    public var status: Int32
    public var output: String
    public var succeeded: Bool { status == 0 }

    public init(status: Int32, output: String) {
        self.status = status
        self.output = output
    }
}

/// Runs shell text through `/bin/zsh -lc` so the user's PATH works.
public enum CommandRunner {
    public static let shell = "/bin/zsh"
    /// How long output is still collected after the shell exited.
    static let drainTimeout: TimeInterval = 1

    /// Runs one command; `onOutput` gets stdout and stderr as they arrive.
    /// Cancelling the task terminates the process.
    public static func run(_ command: String, in directory: URL?, login: Bool = true,
                           onOutput: @escaping @Sendable (String) -> Void = { _ in }) async -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = [login ? "-lc" : "-c", command]
        if let directory { process.currentDirectoryURL = directory }
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let collected = Collected()
        let endOfOutput = Signal()
        pipe.fileHandleForReading.readabilityHandler = { h in
            let data = h.availableData
            // Empty data means end of file: stop, or the handler fires forever.
            guard !data.isEmpty else { h.readabilityHandler = nil; endOfOutput.fire(); return }
            let text = String(decoding: data, as: UTF8.self)
            collected.append(text)
            onOutput(text)
        }
        let exit = ProcessExit()
        // Set before run(), so a fast process cannot finish unnoticed.
        process.terminationHandler = { p in exit.finish(p.terminationStatus) }
        do {
            try process.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            return CommandResult(status: -1, output: L10n.text("Cannot run %@: %@", shell, error.localizedDescription))
        }
        let status: Int32 = await withTaskCancellationHandler {
            await exit.wait()
        } onCancel: {
            process.terminate()
        }
        // Output can still arrive from background children that hold the pipe open
        // (`cmd &`). Wait for it a little, without blocking a thread: a server started
        // in the background must not keep the command from finishing.
        await endOfOutput.wait(timeout: drainTimeout)
        pipe.fileHandleForReading.readabilityHandler = nil
        return CommandResult(status: status, output: collected.text)
    }
}

final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    func append(_ s: String) { lock.withLock { buffer += s } }
    var text: String { lock.withLock { buffer } }
}

/// The exit status of a process, waited for without blocking a thread.
final class ProcessExit: @unchecked Sendable {
    private let lock = NSLock()
    private var status: Int32?
    private var waiter: CheckedContinuation<Int32, Never>?

    func finish(_ s: Int32) {
        let w: CheckedContinuation<Int32, Never>? = lock.withLock {
            status = s
            defer { waiter = nil }
            return waiter
        }
        w?.resume(returning: s)
    }

    func wait() async -> Int32 {
        await withCheckedContinuation { cont in
            let done: Int32? = lock.withLock {
                if let status { return status }
                waiter = cont
                return nil
            }
            if let done { cont.resume(returning: done) }
        }
    }
}

/// Fires once; `wait` returns when fired or after a timeout.
final class Signal: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func fire() {
        let ws: [CheckedContinuation<Void, Never>] = lock.withLock {
            if fired { return [] }
            fired = true
            defer { waiters = [] }
            return waiters
        }
        ws.forEach { $0.resume() }
    }

    func wait(timeout: TimeInterval) async {
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [self] in fire() }
        await withCheckedContinuation { cont in
            let done: Bool = lock.withLock {
                if fired { return true }
                waiters.append(cont)
                return false
            }
            if done { cont.resume() }
        }
    }
}
