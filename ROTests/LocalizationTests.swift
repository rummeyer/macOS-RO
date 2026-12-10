import Foundation
import Testing
import ROCore
@testable import RO

@MainActor
struct LocalizationTests {
    @Test func englishWhileHostingTests() {
        #expect(L10n.language == nil)
        #expect(L10n.appLanguage == nil)
        var p = FileOpProgress()
        p.doneFiles = 3; p.totalFiles = 10
        #expect(ProgressPanel.detail(p) == "3 of 10 items")
    }

    @Test func statusAndProgressInGerman() async {
        let h = await Harness()
        h.scratch.file("left/a.txt")
        await h.refresh()
        L10n.with(language: "de") {
            h.model.run(.function("frobnicate"))
            #expect(h.model.workspace.status == "Unbekannte Funktion: frobnicate")
            h.model.runFunction(.copy)
            #expect(h.model.workspace.status == "Nichts ausgewählt")
            h.model.runFunction(.compare)
            #expect(h.model.workspace.status == "Unterschiede: 1 links, 0 rechts")
            h.leftPane.selectAll()
            #expect(h.leftPane.infoText.hasPrefix("1 Datei, "))
            #expect(h.leftPane.infoText.hasSuffix(" ausgewählt"))

            var p = FileOpProgress()
            p.doneFiles = 3; p.totalFiles = 10
            #expect(ProgressPanel.detail(p) == "3 von 10 Einträgen")
            p.doneBytes = 1; p.totalBytes = 2
            #expect(ProgressPanel.detail(p) == "3 von 10 Einträgen · \(Format.bytes(1)) von \(Format.bytes(2))")
            #expect(String(ro: "Nothing to rename") == "Nichts umzubenennen")
            let n = 2, total = 3
            #expect(String(ro: "\(n) of \(total) entries get a new name") == "2 von 3 Einträgen bekommen einen neuen Namen")
        }
        // Back to English outside the closure.
        h.model.run(.function("frobnicate"))
        #expect(h.model.workspace.status == "Unknown function: frobnicate")
    }
}
