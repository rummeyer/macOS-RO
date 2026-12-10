import Foundation
import Security

// Updates from the GitHub releases of rummeyer/macOS-RO: find out whether a
// newer version is out, download its zip, check that it is RO signed by the
// same team, and swap it in for the running app once RO has quit.

/// A version like "1.2.0" (a leading "v" is ignored, missing parts are 0).
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]

    public init?(_ text: String) {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        let parts = t.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.count <= 4, !parts.contains(nil) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0, y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }

    public var description: String { parts.map(String.init).joined(separator: ".") }
}

/// A newer release with a zip of RO to install.
public struct AvailableUpdate: Sendable, Equatable {
    public let version: AppVersion
    public let download: URL
    public let page: URL
    public let notes: String
}

public enum Updates {
    public static let latestRelease = URL(string: "https://api.github.com/repos/rummeyer/macOS-RO/releases/latest")!
    public static let releasesPage = URL(string: "https://github.com/rummeyer/macOS-RO/releases")!

    private struct Release: Decodable {
        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        let tag_name: String
        let html_url: URL?
        let body: String?
        let draft: Bool?
        let prerelease: Bool?
        let assets: [Asset]
    }

    /// The update in GitHub's answer for the latest release, if it is newer
    /// than `current` and has an `RO-<version>.zip`.
    public static func available(in json: Data, current: AppVersion) throws -> AvailableUpdate? {
        let r = try JSONDecoder().decode(Release.self, from: json)
        guard r.draft != true, r.prerelease != true,
              let version = AppVersion(r.tag_name), current < version else { return nil }
        let wanted = ["RO-\(version).zip", "RO-\(r.tag_name.trimmingCharacters(in: .letters)).zip"]
        guard let zip = r.assets.first(where: { wanted.contains($0.name) })
                ?? r.assets.first(where: { $0.name.hasPrefix("RO") && $0.name.hasSuffix(".zip") })
        else { return nil }
        return AvailableUpdate(version: version, download: zip.browser_download_url,
                               page: r.html_url ?? releasesPage, notes: r.body ?? "")
    }

    /// Asks GitHub for the latest release.
    public static func check(current: AppVersion, session: URLSession = .shared) async throws -> AvailableUpdate? {
        var request = URLRequest(url: latestRelease, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("RO-updater", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode == 404 { return nil }  // no release yet
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError.server((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return try available(in: data, current: current)
    }

    // MARK: Install

    /// Downloads the update and unpacks it into a new temporary folder;
    /// returns the new RO.app, checked with `verify`, and that folder.
    public static func download(_ update: AvailableUpdate, like running: URL,
                                session: URLSession = .shared) async throws -> (app: URL, folder: URL) {
        let (file, response) = try await session.download(from: update.download)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError.server((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("RO-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let zip = dir.appendingPathComponent("update.zip")
        try FileManager.default.moveItem(at: file, to: zip)
        do {
            let app = try unpack(zip, into: dir)
            try verify(app, like: running, version: update.version)
            return (app, dir)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
    }

    /// Unpacks a zip with `ditto` and returns the app bundle in it.
    public static func unpack(_ zip: URL, into dir: URL) throws -> URL {
        let out = dir.appendingPathComponent("unpacked")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", zip.path, out.path]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw UpdateError.unpack }
        let apps = (try? FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "app" } ?? []
        guard apps.count == 1 else { throw UpdateError.unpack }
        return apps[0]
    }

    /// The new app must have a valid signature, the same bundle identifier
    /// and signing team as the running one, and the announced version.
    public static func verify(_ app: URL, like running: URL, version: AppVersion?) throws {
        guard let new = Bundle(url: app), new.bundleIdentifier == Bundle(url: running)?.bundleIdentifier else {
            throw UpdateError.notRO
        }
        if let version {
            guard let v = (new.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init),
                  v == version else { throw UpdateError.wrongVersion }
        }
        guard let team = teamIdentifier(of: running), let id = new.bundleIdentifier else {
            throw UpdateError.unsignedRunning
        }
        // Issued by Apple to our team (a self-made certificate can claim any
        // team in its OU, but not an Apple anchor), for this bundle id.
        let requirement = "anchor apple generic and identifier \"\(id)\" "
            + "and certificate leaf[subject.OU] = \"\(team)\""
        guard validSignature(app, requirement: requirement) else { throw UpdateError.badSignature }
    }

    public static func teamIdentifier(of app: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return nil }
        return dict[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// A valid signature, meeting `requirement` (code requirement language) if given.
    public static func validSignature(_ app: URL, requirement: String? = nil) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        var req: SecRequirement?
        if let requirement {
            guard SecRequirementCreateWithString(requirement as CFString, [], &req) == errSecSuccess else { return false }
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess
    }

    /// A shell script that waits until process `pid` has quit, puts `new` in
    /// place of `old` (keeping the old one until the new one is there),
    /// removes `cleanup` (the download folder) and starts the app with `open`
    /// (unless `relaunch` is false, for tests).
    public static func swapScript(old: URL, new: URL, pid: Int32, cleanup: URL?, relaunch: Bool = true) -> String {
        func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let backup = old.deletingLastPathComponent().appendingPathComponent(".\(old.lastPathComponent).old")
        return """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf \(q(backup.path))
        if mv \(q(old.path)) \(q(backup.path)); then
          if ditto \(q(new.path)) \(q(old.path)); then
            rm -rf \(q(backup.path))
          else
            rm -rf \(q(old.path)); mv \(q(backup.path)) \(q(old.path))
          fi
        fi
        \(cleanup.map { "rm -rf \(q($0.path))" } ?? "true")
        \(relaunch ? "open \(q(old.path))" : "true")
        """
    }

    /// Starts the swap script detached, so it outlives RO; RO quits next.
    public static func startSwap(old: URL, new: URL, pid: Int32, cleanup: URL?,
                                 relaunch: Bool = true) throws -> Process {
        guard FileManager.default.isWritableFile(atPath: old.deletingLastPathComponent().path) else {
            throw UpdateError.notWritable(old.deletingLastPathComponent().path)
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", swapScript(old: old, new: new, pid: pid, cleanup: cleanup, relaunch: relaunch)]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        return p
    }
}

public enum UpdateError: Error, Equatable, LocalizedError {
    case server(Int), unpack, notRO, wrongVersion, unsignedRunning, badSignature, notWritable(String)

    public var errorDescription: String? {
        switch self {
        case .server(let code): L10n.text("GitHub answered with status %lld.", code)
        case .unpack: L10n.text("The download is not a zip with RO in it.")
        case .notRO: L10n.text("The download is not RO.")
        case .wrongVersion: L10n.text("The download has a different version than announced.")
        case .unsignedRunning: L10n.text("This copy of RO is not signed, so it cannot check the update. Install it by hand.")
        case .badSignature: L10n.text("The download is not signed by Rummeyer Consulting GmbH.")
        case .notWritable(let dir): L10n.text("RO cannot write to %@. Install the update by hand.", dir)
        }
    }
}
