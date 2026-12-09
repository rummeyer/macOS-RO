import Foundation
import Testing
@testable import ROCore

@Suite @MainActor struct SelectionFunctionTests {
    func entry(_ name: String, dir: Bool = false, date: TimeInterval = 100) -> Entry {
        Entry(url: URL(fileURLWithPath: "/x/\(name)"), isDirectory: dir, size: dir ? nil : 1,
              modified: Date(timeIntervalSince1970: date))
    }

    @Test func byName() {
        let p = Pane(side: .left)
        p.setListing(URL(fileURLWithPath: "/x"), entries: [entry("a.jpg"), entry("b.png"), entry("c.txt"), entry("pics.jpg", dir: true)])
        #expect(p.select(matching: "*.{jpg,png}", filesOnly: true) == 2)
        #expect(p.selection == ["a.jpg", "b.png"])
        p.select(matching: "#?.txt")
        #expect(p.selection.count == 3)
    }

    @Test func update() {
        let p = Pane(side: .left)
        p.setListing(URL(fileURLWithPath: "/x"), entries: [
            entry("same", date: 100), entry("newer", date: 200), entry("older", date: 50),
            entry("missing"), entry("dir", dir: true), entry("existingdir", dir: true),
        ])
        let other = [entry("same", date: 100.5), entry("NEWER", date: 100), entry("older", date: 100),
                     entry("existingdir", dir: true)]
        #expect(p.selectUpdates(comparedTo: other) == 3)
        #expect(p.selection == ["newer", "missing", "dir"])
    }

    @Test func swapAndCopy() async throws {
        let t = try TempDir()
        let a = try t.dir("a"), b = try t.dir("b")
        let ws = Workspace()
        try await ws.left.load(a)
        try await ws.right.load(b)
        try await ws.swapDirectories()
        #expect(ws.left.url == b.standardizedFileURL && ws.right.url == a.standardizedFileURL)
        ws.activeSide = .right
        try await ws.copyDirectoryToTarget()
        #expect(ws.left.url == a.standardizedFileURL)
        #expect(ws.left.previousDirectory == b.standardizedFileURL)
    }
}

@Suite struct AttributeTests {
    @Test func permissionsText() {
        #expect(Permissions("rwxr-xr-x")?.mode == 0o755)
        #expect(Permissions("644")?.string == "rw-r--r--")
        #expect(Permissions("rwxrwxrwz") == nil)
        #expect(Permissions("rw-") == nil)
        #expect(Permissions(mode: 0o100600).octal == "600")
    }

    @Test func permissionsLockAndTags() throws {
        let t = try TempDir()
        let f = try t.file("f")
        try FileOperations.setPermissions(Permissions("600")!, of: f)
        #expect(Permissions.of(f)?.string == "rw-------")
        try FileOperations.setLocked(true, f)
        #expect(FileOperations.isLocked(f))
        try FileOperations.setLocked(false, f) // so the temp dir can be removed
        #expect(!FileOperations.isLocked(f))
        try FileOperations.setTags(FileOperations.parseTags("Red, work , red,, Blue"), of: f)
        #expect(FileOperations.tags(of: f) == ["Red", "work", "Blue"])
    }
}

@Suite struct KeyComboTests {
    @Test func parse() {
        let k = KeyCombo("cmd+shift+t")!
        #expect(k.key == "t" && k.command && k.shift && !k.option)
        #expect(KeyCombo("Ctrl+Opt+F5")?.key == "f5")
        #expect(KeyCombo("cmd++")?.key == "+")
        #expect(KeyCombo("cmd+,")?.key == ",")
        #expect(KeyCombo("t") == nil)          // no modifier
        #expect(KeyCombo("shift+t") == nil)    // shift alone is typing
        #expect(KeyCombo("hyper+t") == nil)
        #expect(KeyCombo("cmd+") == nil)
        #expect(KeyCombo("cmd+shift+t")?.display == "⇧⌘T")
    }
}
