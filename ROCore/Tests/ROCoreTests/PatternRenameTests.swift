import Foundation
import Testing
@testable import ROCore

@Suite struct PatternRenameTests {
    func new(_ source: String, _ target: String, _ name: String) throws -> String? {
        try RenamePattern(source: source, target: target).newName(for: name)
    }

    @Test(arguments: [
        ("IMG_#?.jpg", "Holiday_#?.jpg", "IMG_0042.jpg", "Holiday_0042.jpg"),
        ("IMG_#?.jpg", "Holiday_#?.jpg", "img_7.JPG", "Holiday_7.jpg"),     // case-insensitive
        ("*.jpeg", "*.jpg", "beach.jpeg", "beach.jpg"),
        ("*.*", "*-copy.*", "a.tar.gz", "a.tar-copy.gz"),
        ("#?_#?.txt", "#?-#?.txt", "a_b_c.txt", "a_b-c.txt"),              // greedy, like the shell
        ("?#?.txt", "#?#?.txt", "abc.txt", "abc.txt"),
        ("?#?.txt", "#?_?.txt", "abc.txt", "a_bc.txt"),                     // wildcards in order
        ("#?", "#?.bak", "notes", "notes.bak"),
        ("#?", "fixed", "notes", "fixed"),                                  // fewer wildcards: dropped
        ("(a|b)#?", "x#?", "banana", "xanana"),                             // groups do not capture
        ("[0-9]#?", "n#?", "7up", "nup"),
        ("*", "'*#?'?", "a", "*a?"),                                        // ' quotes in the target
        ("#?.{jpg,png}", "#?.img", "x.png", "x.img"),
    ])
    func newNames(source: String, target: String, name: String, expected: String) throws {
        #expect(try new(source, target, name) == expected, "\(source) → \(target) on \(name)")
    }

    @Test func noMatchIsNil() throws {
        #expect(try new("IMG_#?.jpg", "x#?", "DSC_1.jpg") == nil)
        #expect(try new("*.jpeg", "*.jpg", "beach.jpg") == nil)
    }

    @Test func invalidPatterns() {
        #expect(throws: FileOpError.self) { try RenamePattern(source: "", target: "x") }
        #expect(throws: FileOpError.self) { try RenamePattern(source: "~(#?.bak)", target: "#?") }
        #expect(throws: FileOpError.self) { try RenamePattern(source: "*.txt", target: "*-*.txt") }
        L10n.with(language: "de") {
            do { _ = try RenamePattern(source: "a", target: "#?") } catch {
                #expect("\(error)" == "Das Ziel hat mehr Platzhalter (1) als die Quelle (0)")
            }
        }
    }

    @Test func previewFindsProblems() throws {
        let names = ["IMG_1.jpg", "IMG_2.jpg", "IMG_3.jpg", "other.txt"]
        var p = RenamePreview(names: names, pattern: try RenamePattern(source: "IMG_#?.jpg", target: "Pic#?.jpg"),
                              existing: Set(names + ["Pic3.JPG"]))
        #expect(p.items.map(\.newName) == ["Pic1.jpg", "Pic2.jpg", "Pic3.jpg", nil])
        #expect(p.items.map(\.problem) == [nil, nil, .exists, nil])
        #expect(!p.canRename && p.hasProblems)

        p = RenamePreview(names: names, pattern: try RenamePattern(source: "IMG_#?.jpg", target: "same.jpg"),
                          existing: Set(names))
        #expect(p.items.prefix(3).allSatisfy { $0.problem == .duplicate })

        p = RenamePreview(names: names, pattern: try RenamePattern(source: "IMG_#?.jpg", target: "#?"),
                          existing: Set(names))
        #expect(p.items.map(\.newName) == ["1", "2", "3", nil])
        p = RenamePreview(names: ["x.jpg", "a.jpg"], pattern: try RenamePattern(source: "#?.jpg", target: "#?"),
                          existing: ["x.jpg", "a.jpg"])
        #expect(p.canRename)
        p = RenamePreview(names: ["x.txt"], pattern: try RenamePattern(source: "x#?", target: "#?"), existing: [])
        #expect(p.items[0].newName == ".txt" && p.items[0].problem == nil)
        p = RenamePreview(names: ["xy"], pattern: try RenamePattern(source: "x#?", target: "a/#?"), existing: [])
        #expect(p.items[0].problem == .invalid)
        p = RenamePreview(names: [".."], pattern: try RenamePattern(source: "#?", target: "#?."), existing: [])
        #expect(p.items[0].newName == "..." && p.items[0].problem == nil)
        p = RenamePreview(names: ["x"], pattern: try RenamePattern(source: "x#?", target: "#?"), existing: [])
        #expect(p.items[0].problem == .invalid)                              // empty name
        // A selected entry the pattern does not match keeps its name: in the way.
        p = RenamePreview(names: ["a.jpeg", "a.jpg"], pattern: try RenamePattern(source: "*.jpeg", target: "*.jpg"),
                          existing: ["a.jpeg", "a.jpg"])
        #expect(p.items.map(\.problem) == [.exists, nil])
        // Nothing changes: nothing to do, but no problem either.
        p = RenamePreview(names: ["a"], pattern: try RenamePattern(source: "#?", target: "#?"), existing: ["a"])
        #expect(!p.canRename && !p.hasProblems && !p.items[0].changes)
        L10n.with(language: "de") { #expect(RenamePreview.Problem.duplicate.message == "Name doppelt") }
    }

    @Test func swapsAndChainsArePossible() throws {
        let p = RenamePreview(names: ["a", "b", "c"], pattern: try RenamePattern(source: "?", target: "?x"),
                              existing: ["a", "b", "c", "ax"])
        #expect(p.items.map(\.problem) == [.exists, nil, nil])
        // A chain: "ax" is freed by the other rename.
        let chain = RenamePreview(names: ["a", "ax"], pattern: try RenamePattern(source: "a#?", target: "a#?x"),
                                  existing: ["a", "ax"])
        #expect(chain.items.map(\.newName) == ["ax", "axx"] && chain.canRename)
    }

    @Test func planOrdersChainsAndBreaksCycles() throws {
        // Independent renames keep their order.
        #expect(try RenamePlan.steps([("a", "x"), ("b", "y")], existing: ["a", "b"])
            == [.init("a", "x"), .init("b", "y")])
        // A chain runs back to front.
        #expect(try RenamePlan.steps([("a", "b"), ("b", "c")], existing: ["a", "b"])
            == [.init("b", "c"), .init("a", "b")])
        // A swap goes through a temporary name.
        #expect(try RenamePlan.steps([("a", "b"), ("b", "a")], existing: ["a", "b", ".ro-rename-1"])
            == [.init("a", ".ro-rename-2"), .init("b", "a"), .init(".ro-rename-2", "b")])
        // A three-cycle.
        let cycle = try RenamePlan.steps([("1", "2"), ("2", "3"), ("3", "1")], existing: ["1", "2", "3"])
        #expect(cycle.count == 4)
        #expect(simulate(cycle, on: ["1": "one", "2": "two", "3": "three"]) == ["2": "one", "3": "two", "1": "three"])
        // Case-only renames need nothing special.
        #expect(try RenamePlan.steps([("a", "A")], existing: ["a"]) == [.init("a", "A")])
        // Unchanged entries are left out.
        #expect(try RenamePlan.steps([("a", "a")], existing: ["a"]).isEmpty)
        // Taken or doubled names are refused.
        #expect(throws: FileOpError.self) { try RenamePlan.steps([("a", "b")], existing: ["a", "B"]) }
        #expect(throws: FileOpError.self) { try RenamePlan.steps([("a", "x"), ("b", "X")], existing: ["a", "b"]) }
    }

    /// Runs steps on a dictionary name → contents; nil if a step hits a taken name.
    func simulate(_ steps: [RenamePlan.Step], on files: [String: String]) -> [String: String]? {
        var files = files
        for s in steps {
            guard let v = files[s.from], files[s.to] == nil else { return nil }
            files[s.from] = nil
            files[s.to] = v
        }
        return files
    }

    @Test func renameOnDisk() throws {
        let t = try TempDir()
        try t.file("IMG_1.jpg", "1"); try t.file("IMG_2.jpg", "2"); try t.file("keep.txt", "k")
        let names = ["IMG_1.jpg", "IMG_2.jpg"]
        let pattern = try RenamePattern(source: "IMG_#?.jpg", target: "Holiday_#?.jpg")
        let preview = RenamePreview(names: names, pattern: pattern, existing: ["IMG_1.jpg", "IMG_2.jpg", "keep.txt"])
        let steps = try RenamePlan.steps(preview.renames, existing: ["IMG_1.jpg", "IMG_2.jpg", "keep.txt"])
        let urls = try FileOperations.rename(steps, in: t.url)
        #expect(urls.map(\.lastPathComponent) == ["Holiday_1.jpg", "Holiday_2.jpg"])
        #expect(try t.read("Holiday_1.jpg") == "1" && t.read("Holiday_2.jpg") == "2")
        #expect(!t.exists("IMG_1.jpg") && t.exists("keep.txt"))

        // A swap on disk.
        try t.file("a", "A"); try t.file("b", "B")
        let swap = try RenamePlan.steps([("a", "b"), ("b", "a")], existing: ["a", "b"])
        #expect(try FileOperations.rename(swap, in: t.url).map(\.lastPathComponent).sorted() == ["a", "b"])
        #expect(try t.read("a") == "B" && t.read("b") == "A")
        #expect(!t.exists(".ro-rename-1"))
    }

    @Test func failedRenameIsUndone() throws {
        let t = try TempDir()
        try t.file("a", "A"); try t.file("b", "B"); try t.file("taken", "T")
        // The second step hits a name the plan did not know about.
        let steps = [RenamePlan.Step("a", "x"), RenamePlan.Step("b", "taken")]
        #expect(throws: FileOpError.self) { try FileOperations.rename(steps, in: t.url) }
        #expect(try t.read("a") == "A" && t.read("b") == "B" && t.read("taken") == "T")
        #expect(!t.exists("x"))
    }
}
