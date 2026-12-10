import AppKit
import Testing
import ROCore
@testable import RO

@MainActor
struct KeyTests {
    @Test func returnEntersTheSelectedFolder() async {
        let h = await Harness()
        h.scratch.dir("left/inner")
        await h.select(["inner"])
        #expect(h.model.handleKey(key(KeyCode.returnKey, "\r"), side: .left))
        await eventually { h.leftPane.url?.lastPathComponent == "inner" }
    }

    @Test func returnWithoutSelectionOrOnOtherPagesIsNotHandled() async {
        let h = await Harness()
        #expect(!h.model.handleKey(key(KeyCode.returnKey, "\r"), side: .left))
        h.scratch.dir("left/inner")
        await h.select(["inner"])
        h.leftPane.page = .buffers
        #expect(!h.model.handleKey(key(KeyCode.enter, "\u{3}"), side: .left))
        #expect(!h.model.handleKey(key(KeyCode.delete, "\u{7f}"), side: .left))
        #expect(!h.model.handleKey(key(KeyCode.delete, "\u{7f}", .command), side: .left))
    }

    @Test func backspaceGoesUp() async {
        let h = await Harness()
        let sub = h.scratch.dir("left/sub")
        await h.model.load(.left, sub)
        #expect(h.model.handleKey(key(KeyCode.delete, "\u{7f}"), side: .left))
        await eventually { same(h.leftPane.url, h.left) }
    }

    @Test func commandBackspaceDeletesToTheTrash() async {
        let h = await Harness()
        h.scratch.file("left/junk.txt")
        await h.select(["junk.txt"])
        #expect(h.model.handleKey(key(KeyCode.delete, "\u{7f}", .command), side: .left))
        await eventually { !h.scratch.exists("left/junk.txt") }
        await settle(h.model)
        #expect(h.trash.items.map(\.lastPathComponent) == ["junk.txt"])
    }

    /// ⌥ comes from the key event, not from the keyboard's state when the function runs.
    @Test func commandOptionBackspaceDeletesForReal() async {
        let h = await Harness()
        h.scratch.file("left/junk.txt")
        await h.select(["junk.txt"])
        #expect(h.model.handleKey(key(KeyCode.delete, "\u{7f}", [.command, .option]), side: .left))
        let prompt = await answer(h.model) { _ in .button(0) }
        #expect(prompt?.title.contains("permanently") == true)
        await eventually { !h.scratch.exists("left/junk.txt") }
        await settle(h.model)
        #expect(h.trash.items.isEmpty)
    }

    @Test func tabGraveAndSectionSwitchSides() async {
        let h = await Harness()
        #expect(h.model.handleKey(key(KeyCode.tab, "\t"), side: .left))
        #expect(h.model.workspace.activeSide == .right)
        #expect(h.model.handleKey(key(KeyCode.grave, "`"), side: .right))
        #expect(h.model.workspace.activeSide == .left)
        #expect(h.model.handleKey(key(KeyCode.isoSection, "^"), side: .left))
        #expect(h.model.workspace.activeSide == .right)
        #expect(h.model.handleKey(key(KeyCode.tab, "\t", .shift), side: .right))
        #expect(h.model.workspace.activeSide == .left)
    }

    @Test func optionTabSwitchesBanks() async {
        let h = await Harness()
        #expect(h.model.handleKey(key(KeyCode.tab, "\t", .option), side: .left))
        #expect(h.model.bank == 1)
        #expect(h.model.handleKey(key(KeyCode.tab, "\t", [.option, .shift]), side: .left))
        #expect(h.model.bank == 0)
    }

    @Test func spaceIsQuickLook() async {
        let h = await Harness()
        h.scratch.file("left/pic.png")
        await h.select(["pic.png"])
        #expect(h.model.handleKey(key(KeyCode.space, " "), side: .left))
        #expect(h.spy.quickLooked.first?.map(\.lastPathComponent) == ["pic.png"])
    }

    @Test func underlinedLetterPressesItsButton() async {
        var c = ROConfig.defaults
        c.banks = [[.fn("_All", "all"), .fn("_None", "none"), nil]]
        let h = await Harness(config: c)
        h.scratch.file("left/a")
        h.scratch.file("left/b")
        await h.refresh()
        #expect(h.model.handleKey(key(0, "a"), side: .left))
        #expect(h.leftPane.selection == ["a", "b"])
        #expect(h.model.handleKey(key(0, "N", .shift), side: .left))
        #expect(h.leftPane.selection.isEmpty)
        #expect(!h.model.handleKey(key(0, "z"), side: .left))
        #expect(!h.model.handleKey(key(0, "a", .command), side: .left))
        #expect(!h.model.handleKey(key(0, "-"), side: .left))
    }
}
