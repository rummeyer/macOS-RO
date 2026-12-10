import Foundation
import Testing
import ROCore
@testable import RO

/// Installs a signed "newer" copy of this very app over another copy, in a
/// temporary folder. Needs a signing identity (skipped on CI without one).
struct UpdateInstallTests {
    private func run(_ tool: String, _ args: [String]) throws -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus, text)
    }

    @Test func installsASignedUpdate() throws {
        let running = Bundle.main.bundleURL
        guard let team = Updates.teamIdentifier(of: running) else { return }
        let (_, identities) = try run("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"])
        let hashes = identities.split(separator: "\n")
            .filter { $0.contains("Apple Development") || $0.contains("Developer ID Application") }
            .compactMap { $0.split(separator: " ").dropFirst().first.map(String.init) }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ROUpdateTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let installed = dir.appendingPathComponent("Applications/RO.app")
        let build = dir.appendingPathComponent("build/RO.app")
        try FileManager.default.createDirectory(at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: build.deletingLastPathComponent(), withIntermediateDirectories: true)
        #expect(try run("/usr/bin/ditto", [running.path, installed.path]).0 == 0)
        #expect(try run("/usr/bin/ditto", [running.path, build.path]).0 == 0)
        // The test bundle inside would need its own signature; a release has none.
        try? FileManager.default.removeItem(at: build.appendingPathComponent("Contents/PlugIns"))
        let plist = build.appendingPathComponent("Contents/Info.plist").path
        #expect(try run("/usr/libexec/PlistBuddy", ["-c", "Set :CFBundleShortVersionString 9.9.9", plist]).0 == 0)
        // An identity of the running app's team (there may be others).
        var signedByTeam = false
        for hash in hashes {
            _ = try run("/usr/bin/codesign", ["--force", "--deep", "--sign", hash, build.path])
            if Updates.teamIdentifier(of: build) == team { signedByTeam = true; break }
        }
        guard signedByTeam else { return }
        let zip = dir.appendingPathComponent("RO-9.9.9.zip")
        #expect(try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", build.path, zip.path]).0 == 0)

        let download = dir.appendingPathComponent("download")
        try FileManager.default.createDirectory(at: download, withIntermediateDirectories: true)
        let new = try Updates.unpack(zip, into: download)
        try Updates.verify(new, like: installed, version: AppVersion("9.9.9"))
        // A tampered copy is refused.
        try Data("x".utf8).write(to: new.appendingPathComponent("Contents/Resources/tampered"))
        #expect(throws: UpdateError.badSignature) { try Updates.verify(new, like: installed, version: AppVersion("9.9.9")) }
        try FileManager.default.removeItem(at: new.appendingPathComponent("Contents/Resources/tampered"))

        let swap = try Updates.startSwap(old: installed, new: new, pid: 999_999, cleanup: download, relaunch: false)
        swap.waitUntilExit()
        #expect(Bundle(url: installed).flatMap { _ in
            NSDictionary(contentsOf: installed.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
        } == "9.9.9")
        #expect(Updates.validSignature(installed))
        #expect(!FileManager.default.fileExists(atPath: download.path))
    }
}
