import SwiftUI
import Testing
import ROCore
@testable import RO

@MainActor
struct SmallPartsTests {
    @Test func promptAnswers() {
        let choice = Prompt(title: "t", buttons: ["A", "B", "C"], cancelIndex: 2)
        #expect(choice.answer(for: 0) == .button(0))
        #expect(choice.answer(for: 1) == .button(1))
        #expect(choice.answer(for: 2) == .cancel)
        let text = Prompt(title: "t", kind: .text(placeholder: ""), buttons: ["OK", "Other", "Cancel"], cancelIndex: 2, text: "hi")
        #expect(text.answer(for: 0) == .text("hi"))
        #expect(text.answer(for: 1) == .button(1))
        let when = Date(timeIntervalSince1970: 5)
        let date = Prompt(title: "t", kind: .date, buttons: ["Set", "Other"], date: when)
        #expect(date.answer(for: 0) == .date(when))
        #expect(date.answer(for: 1) == .button(1))
    }

    @Test func promptHelpers() async {
        let h = await Harness()
        async let yes = h.model.confirm("Sure?", ok: "Yes")
        await answer(h.model, title: "Sure?") { _ in .button(0) }
        #expect(await yes)
        async let text = h.model.askText("Name")
        await answer(h.model) { _ in .button(1) }
        #expect(await text == nil)
        async let date = h.model.askDate("When", initial: Date())
        await answer(h.model) { _ in .cancel }
        #expect(await date == nil)
        async let choice = h.model.choose("Pick", buttons: ["a", "b"])
        await answer(h.model) { _ in .text("odd") }
        #expect(await choice == nil)
    }

    /// Closing the main window asks to quit once; Cancel brings the window back
    /// (it used to ask again and again, because the requester was the last window).
    @Test func closingTheMainWindowQuitsOrComesBack() async {
        let delegate = AppDelegate()
        var quits = 0, reopened = 0
        delegate.terminate = { quits += 1 }
        delegate.reopenMain = { reopened += 1 }
        #expect(!delegate.applicationShouldTerminateAfterLastWindowClosed(NSApp))
        delegate.mainWindowClosed()
        for _ in 0..<50 where quits == 0 { await Task.yield(); try? await Task.sleep(for: .milliseconds(10)) }
        #expect(quits == 1 && reopened == 1)
    }

    @Test func keyComboShortcuts() {
        func sc(_ s: String) -> KeyboardShortcut? { KeyCombo(s)?.shortcut }
        #expect(sc("cmd+shift+t") == KeyboardShortcut("t", modifiers: [.command, .shift]))
        #expect(sc("ctrl+opt+space") == KeyboardShortcut(.space, modifiers: [.control, .option]))
        for (name, key) in [("tab", KeyEquivalent.tab), ("return", .return), ("enter", .return), ("esc", .escape),
                            ("escape", .escape), ("delete", .delete), ("up", .upArrow), ("down", .downArrow),
                            ("left", .leftArrow), ("right", .rightArrow), ("home", .home), ("end", .end),
                            ("pageup", .pageUp), ("pagedown", .pageDown)] {
            #expect(sc("cmd+\(name)")?.key == key, "\(name)")
        }
        #expect(sc("cmd+f5")?.key == KeyEquivalent(Character(UnicodeScalar(0xF708)!)))
        #expect(sc("cmd+f30")?.key == KeyEquivalent("f"))
    }

    @Test func runningOperationCancel() async {
        let op = RunningOperation(title: "X")
        let t = Task { try? await Task.sleep(for: .seconds(5)); return Task.isCancelled }
        op.task = Task { _ = await t.value }
        op.cancel()
        #expect(op.task?.isCancelled == true)
        t.cancel()
    }

    @Test func systemActionsLiveIsComplete() {
        // Only checks that the live actions exist; calling them would act on the desktop.
        let live = SystemActions.live
        _ = live.isActive()
    }
}
