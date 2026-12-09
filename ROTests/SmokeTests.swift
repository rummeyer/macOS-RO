import Foundation
import Testing
import ROCore
@testable import RO

@MainActor
struct SmokeTests {
    @Test func harnessLoadsScratchDirectories() async {
        let h = await Harness()
        h.scratch.file("left/a.txt")
        await h.refresh()
        #expect(h.leftPane.url?.standardizedFileURL == h.left.standardizedFileURL)
        #expect(h.leftPane.entries.map(\.name) == ["a.txt"])
        #expect(h.model.configURL.path.hasPrefix(h.scratch.url.path))
    }

    @Test func hostUsesThrowawayConfig() {
        #expect(AppModel.isRunningTests)
        let m = AppModel.forThisProcess()
        #expect(!m.configURL.path.contains("Application Support"))
    }
}
