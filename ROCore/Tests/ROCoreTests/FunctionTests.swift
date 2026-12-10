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

    @Test func compareListings() {
        func file(_ name: String, size: Int64 = 1, date: TimeInterval = 100) -> Entry {
            Entry(url: URL(fileURLWithPath: "/x/\(name)"), isDirectory: false, size: size,
                  modified: Date(timeIntervalSince1970: date))
        }
        let left = [file("same"), file("rounded", date: 100), file("bigger", size: 2), file("newer", date: 200),
                    file("onlyleft"), entry("bothdirs", dir: true), entry("dironlyleft", dir: true),
                    file("kind"), file("Case")]
        let right = [file("same"), file("rounded", date: 100.9), file("bigger"), file("newer"),
                     file("onlyright"), entry("bothdirs", dir: true, date: 500), entry("dironlyright", dir: true),
                     entry("kind", dir: true), file("case")]
        let d = Compare.differences(left, right)
        #expect(d.left == ["bigger", "newer", "onlyleft", "dironlyleft", "kind"])
        #expect(d.right == ["bigger", "newer", "onlyright", "dironlyright", "kind"])
        #expect(Compare.differences([], []).left.isEmpty)
        // Older on the other side counts too (unlike UPDATE).
        #expect(Compare.differing([file("a", date: 50)], from: [file("a", date: 100)]) == ["a"])
    }

    @Test func compareSelectsInBothPanes() async throws {
        let t = try TempDir()
        let old = Date(timeIntervalSinceNow: -3600)
        try t.file("a/same", "x", modified: old)
        try t.file("b/same", "x", modified: old)
        try t.file("a/size", "xx", modified: old)
        try t.file("b/size", "x", modified: old)
        try t.file("a/date", "x", modified: old)
        try t.file("b/date", "x", modified: Date())
        try t.file("a/onlya")
        try t.file("b/onlyb")
        try t.file("a/dir/inner", "1")
        try t.file("b/dir/inner", "different")   // not compared: no recursion
        try t.dir("b/onlybdir")
        let ws = Workspace()
        try await ws.left.load(t.url.appendingPathComponent("a"))
        try await ws.right.load(t.url.appendingPathComponent("b"))
        ws.left.selection = ["same"]
        let n = ws.compare()
        #expect(n.left == 3 && n.right == 4)
        #expect(ws.left.selection == ["size", "date", "onlya"])
        #expect(ws.right.selection == ["size", "date", "onlyb", "onlybdir"])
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

    @Test func carbonModifiers() {
        #expect(KeyCombo("cmd+t")?.carbonModifiers == 0x100)
        #expect(KeyCombo("ctrl+opt+shift+cmd+t")?.carbonModifiers == 0x1B00)
    }

    @Test func keyCodes() {
        #expect(KeyCombo("cmd+a")?.keyCode() == 0)
        #expect(KeyCombo("ctrl+opt+f5")?.keyCode() == 96)
        #expect(KeyCombo("ctrl+opt+space")?.keyCode() == 49)
        #expect(KeyCombo("cmd+,")?.keyCode() == 43)
        // The current layout wins over the US one (German: Z and Y are swapped).
        #expect(KeyCombo("cmd+z")?.keyCode(layout: ["z": 16]) == 16)
        #expect(KeyCombo("cmd+z")?.keyCode(layout: ["y": 6]) == 6)
        #expect(KeyCombo("cmd++")?.keyCode() == nil)
        #expect(KeyCombo("cmd+f99")?.keyCode() == nil)
    }

    @Test func globalHotKeyPlan() {
        let keys = [
            HotKey(key: "cmd+shift+t", function: "terminal"),               // local only
            HotKey(key: "ctrl+opt+r", function: "front", global: true),
            HotKey(key: "ctrl+opt+x", command: "open .", global: true),
            HotKey(key: "opt+ctrl+r", function: "reveal", global: true),     // same combo again
            HotKey(key: "ctrl+opt+", function: "front", global: true),       // invalid
            HotKey(key: "ctrl+opt++", function: "front", global: true),      // no key code
        ]
        let plan = GlobalHotKey.plan(keys)
        #expect(plan.valid == [
            GlobalHotKey(keyCode: 15, modifiers: 0x1800, action: .function("front"), display: "⌃⌥R"),
            GlobalHotKey(keyCode: 7, modifiers: 0x1800, action: .command("open ."), display: "⌃⌥X"),
        ])
        #expect(plan.invalid == ["⌃⌥R", "ctrl+opt+", "⌃⌥+"])
        // The layout decides where a character is.
        #expect(GlobalHotKey.plan([HotKey(key: "ctrl+opt+z", function: "front", global: true)],
                                  layout: ["z": 16]).valid.first?.keyCode == 16)
        #expect(GlobalHotKey.plan([]).valid.isEmpty)
    }

    @Test func frontFunction() {
        #expect(ROFunction(name: "FRONT") == .front)
        let defaults = ROConfig.defaults.hotKeys.filter(\.global)
        #expect(defaults == [HotKey(key: "ctrl+opt+r", function: "front", global: true)])
    }
}
