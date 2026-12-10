import Foundation
import Testing
@testable import ROCore

struct UpdateTests {
    @Test func versions() throws {
        let v = try #require(AppVersion("v1.2.3"))
        #expect(v.description == "1.2.3")
        #expect(AppVersion("1.0")! == AppVersion("1.0.0")!)
        #expect(AppVersion("1.0.0")! < AppVersion("1.0.1")!)
        #expect(AppVersion("1.9.0")! < AppVersion("1.10.0")!)
        #expect(!(AppVersion("2.0")! < AppVersion("1.99")!))
        #expect(AppVersion("") == nil)
        #expect(AppVersion("1.x") == nil)
        #expect(AppVersion("1.0-beta") == nil)
    }

    private func release(tag: String, assets: [String], draft: Bool = false, prerelease: Bool = false) -> Data {
        let list = assets.map {
            #"{"name": "\#($0)", "browser_download_url": "https://github.com/rummeyer/macOS-RO/releases/download/\#(tag)/\#($0)"}"#
        }.joined(separator: ",")
        return Data(#"""
        {"tag_name": "\#(tag)", "html_url": "https://github.com/rummeyer/macOS-RO/releases/tag/\#(tag)",
         "body": "Notes", "draft": \#(draft), "prerelease": \#(prerelease), "assets": [\#(list)]}
        """#.utf8)
    }

    @Test func newerReleaseWithItsZip() throws {
        let u = try #require(try Updates.available(in: release(tag: "v1.1.0", assets: ["Other.dmg", "RO-1.1.0.zip"]),
                                                   current: AppVersion("1.0.0")!))
        #expect(u.version == AppVersion("1.1.0")!)
        #expect(u.download.lastPathComponent == "RO-1.1.0.zip")
        #expect(u.page.absoluteString.hasSuffix("/tag/v1.1.0"))
        #expect(u.notes == "Notes")
    }

    @Test func noUpdateWhenSameOlderDraftOrWithoutZip() throws {
        let current = AppVersion("1.1.0")!
        #expect(try Updates.available(in: release(tag: "v1.1.0", assets: ["RO-1.1.0.zip"]), current: current) == nil)
        #expect(try Updates.available(in: release(tag: "v1.0.0", assets: ["RO-1.0.0.zip"]), current: current) == nil)
        #expect(try Updates.available(in: release(tag: "v2.0.0", assets: ["RO-2.0.0.zip"], draft: true),
                                      current: current) == nil)
        #expect(try Updates.available(in: release(tag: "v2.0.0", assets: ["RO-2.0.0.zip"], prerelease: true),
                                      current: current) == nil)
        #expect(try Updates.available(in: release(tag: "v2.0.0", assets: ["notes.txt"]), current: current) == nil)
        #expect(try Updates.available(in: release(tag: "nightly", assets: ["RO.zip"]), current: current) == nil)
    }

    /// A minimal app bundle (unsigned).
    private func app(in dir: URL, name: String = "RO.app", id: String = "com.rummeyer.RO",
                     version: String = "1.0.0", marker: String = "") throws -> URL {
        let app = dir.appendingPathComponent(name)
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version,
                                    "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        try Data(marker.utf8).write(to: contents.appendingPathComponent("marker"))
        return app
    }

    @Test func verifyRejectsOtherAppsVersionsAndUnsignedCopies() throws {
        let t = try TempDir()
        let running = try app(in: t.dir("running"))
        let other = try app(in: t.dir("other"), id: "com.example.Other", version: "1.1.0")
        let wrong = try app(in: t.dir("wrong"), version: "1.0.5")
        let unsigned = try app(in: t.dir("new"), version: "1.1.0")
        #expect(throws: UpdateError.notRO) { try Updates.verify(other, like: running, version: AppVersion("1.1.0")) }
        #expect(throws: UpdateError.wrongVersion) { try Updates.verify(wrong, like: running, version: AppVersion("1.1.0")) }
        // The running copy has no team, so nothing can be checked against it.
        #expect(throws: UpdateError.unsignedRunning) {
            try Updates.verify(unsigned, like: running, version: AppVersion("1.1.0"))
        }
        #expect(Updates.teamIdentifier(of: unsigned) == nil)
        #expect(!Updates.validSignature(unsigned))
    }

    @Test func verifyRejectsAnUnsignedUpdateForASignedApp() throws {
        // /System/Applications apps are signed by Apple (no team); a signed
        // copy of a tool from Xcode would be better, but this needs nothing.
        let t = try TempDir()
        let running = try app(in: t.dir("running"))
        let unsigned = try app(in: t.dir("new"), version: "1.1.0")
        try sign(running)
        guard Updates.teamIdentifier(of: running) != nil else { return }  // no signing identity here
        #expect(throws: UpdateError.badSignature) {
            try Updates.verify(unsigned, like: running, version: AppVersion("1.1.0"))
        }
    }

    /// Signs with the first Apple Development / Developer ID identity, if any.
    private func sign(_ app: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-identity", "-v", "-p", "codesigning"]
        let out = Pipe()
        p.standardOutput = out
        try p.run()
        p.waitUntilExit()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard let line = text.split(separator: "\n").first(where: { $0.contains("Apple Development") || $0.contains("Developer ID Application") }),
              let hash = line.split(separator: " ").dropFirst().first else { return }
        let s = Process()
        s.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        s.arguments = ["--force", "--sign", String(hash), app.path]
        s.standardError = FileHandle.nullDevice
        try s.run()
        s.waitUntilExit()
    }

    @Test func unpackFindsTheApp() throws {
        let t = try TempDir()
        let source = try app(in: t.dir("src"), version: "1.1.0")
        let zip = t.url.appendingPathComponent("RO-1.1.0.zip")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", "--keepParent", source.path, zip.path]
        try p.run()
        p.waitUntilExit()
        let unpacked = try Updates.unpack(zip, into: t.dir("download"))
        #expect(unpacked.lastPathComponent == "RO.app")
        #expect(Bundle(url: unpacked)?.bundleIdentifier == "com.rummeyer.RO")
        let notAZip = try t.file("bad.zip", "nope")
        #expect(throws: UpdateError.unpack) { try Updates.unpack(notAZip, into: t.dir("bad")) }
    }

    @Test func swapReplacesTheAppAfterTheProcessQuits() throws {
        let t = try TempDir()
        let installed = try app(in: t.dir("Applications"), marker: "old")
        let download = try t.dir("download")
        let new = try app(in: download.appendingPathComponent("unpacked"), version: "1.1.0", marker: "new")
        // A process that is still running when the swap starts.
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["0.5"]
        try sleeper.run()
        let swap = try Updates.startSwap(old: installed, new: new, pid: sleeper.processIdentifier,
                                         cleanup: download, relaunch: false)
        Thread.sleep(forTimeInterval: 0.2)
        #expect(try String(contentsOf: installed.appendingPathComponent("Contents/marker"), encoding: .utf8) == "old")
        swap.waitUntilExit()
        #expect(try String(contentsOf: installed.appendingPathComponent("Contents/marker"), encoding: .utf8) == "new")
        #expect(Bundle(url: installed)?.infoDictionary?["CFBundleShortVersionString"] as? String == "1.1.0")
        #expect(!FileManager.default.fileExists(atPath: download.path))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: installed.deletingLastPathComponent().path)
        #expect(leftovers == ["RO.app"])
    }

    @Test func swapKeepsTheOldAppWhenTheNewOneIsMissing() throws {
        let t = try TempDir()
        let installed = try app(in: t.dir("Applications"), marker: "old")
        let missing = t.url.appendingPathComponent("gone/RO.app")
        let swap = try Updates.startSwap(old: installed, new: missing, pid: 999_999, cleanup: nil, relaunch: false)
        swap.waitUntilExit()
        #expect(try String(contentsOf: installed.appendingPathComponent("Contents/marker"), encoding: .utf8) == "old")
    }

    @Test func swapNeedsAWritableFolder() throws {
        #expect(throws: UpdateError.notWritable("/System/Applications")) {
            try Updates.startSwap(old: URL(fileURLWithPath: "/System/Applications/Calculator.app"),
                                  new: URL(fileURLWithPath: "/tmp/x.app"), pid: 1, cleanup: nil, relaunch: false)
        }
    }

    @Test func swapThatCannotMoveTheOldAppStillCleansUp() throws {
        let t = try TempDir()
        let apps = try t.dir("Applications")
        let installed = try app(in: apps, marker: "old")
        let download = try t.dir("download")
        let new = try app(in: download.appendingPathComponent("unpacked"), version: "1.1.0", marker: "new")
        // A read-only folder: the old app cannot be moved aside.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: apps.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: apps.path) }
        let script = Updates.swapScript(old: installed, new: new, pid: 999_999, cleanup: download, relaunch: false)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script]
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
        #expect(try String(contentsOf: installed.appendingPathComponent("Contents/marker"), encoding: .utf8) == "old")
        #expect(!FileManager.default.fileExists(atPath: download.path))
    }

    @Test func requirementsAreChecked() throws {
        // Apple's own apps have a valid signature, but no developer team.
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        #expect(Updates.validSignature(calculator))
        #expect(!Updates.validSignature(calculator, requirement:
            "anchor apple generic and certificate leaf[subject.OU] = \"2JQQ4S3FLN\""))
        #expect(!Updates.validSignature(calculator, requirement: "this is not a requirement"))
    }
}
