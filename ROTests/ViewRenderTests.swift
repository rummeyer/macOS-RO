import AppKit
import SwiftUI
import Testing
import ROCore
@testable import RO

/// Holds a config so settings pages get a real binding.
private struct WithConfig<Content: View>: View {
    @State var config: ROConfig
    let content: (Binding<ROConfig>) -> Content
    var body: some View { content($config) }
}

/// Renders a view in a window that is never shown and returns the bitmap.
@MainActor
@discardableResult
private func render<V: View>(_ view: V, model: AppModel, theme: Theme = .modern,
                             size: CGSize = CGSize(width: 900, height: 600)) -> NSBitmapImageRep? {
    let host = NSHostingView(rootView: view.environment(model).environment(\.theme, theme))
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    host.frame = NSRect(origin: .zero, size: size)
    host.layoutSubtreeIfNeeded()
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)
    if let rep { host.cacheDisplay(in: host.bounds, to: rep) }
    window.contentView = nil
    return rep
}

@MainActor
struct ViewRenderTests {
    private func filled() async -> Harness {
        let h = await Harness()
        h.scratch.file("left/a.txt", "a")
        h.scratch.file("left/b.png", "b")
        h.scratch.dir("left/folder")
        for i in 0..<60 { h.scratch.file("right/file\(i)") }
        await h.refresh()
        h.leftPane.selection = ["a.txt"]
        return h
    }

    @Test(arguments: ThemeName.allCases)
    func mainWindow(themeName: ThemeName) async {
        let h = await filled()
        let theme = Theme.named(themeName)
        #expect(render(MainView(), model: h.model, theme: theme) != nil)
        h.leftPane.page = .buffers
        h.rightPane.page = .volumes
        h.model.workspace.status = "Hello"
        #expect(render(MainView(), model: h.model, theme: theme) != nil)
        h.model.folded = .right
        render(MainView(), model: h.model, theme: theme)
        var c = h.model.config
        c.general.driveButtons = .active
        h.model.useConfig(c)
        render(MainView(), model: h.model, theme: theme)
    }

    @Test(arguments: ThemeName.allCases)
    func panesAndBars(themeName: ThemeName) async {
        let h = await filled()
        let theme = Theme.named(themeName)
        render(PaneView(pane: h.leftPane), model: h.model, theme: theme, size: CGSize(width: 450, height: 500))
        render(DriveBar(side: .left), model: h.model, theme: theme)
        render(DriveBar(side: nil), model: h.model, theme: theme)
        var c = h.model.config
        c.general.driveIcons = true
        h.model.useConfig(c)
        render(DriveBar(side: .left), model: h.model, theme: theme)
        render(StatusBar(), model: h.model, theme: theme)
        render(ButtonBank(), model: h.model, theme: theme)
        render(BuffersList(pane: h.leftPane), model: h.model, theme: theme)
        render(VolumesList(pane: h.leftPane), model: h.model, theme: theme)
        render(OutputWindow(), model: h.model, theme: theme)
        for kind in [BevelKind.raised, .recessed, .raisedOpenTop, .ridge] {
            render(Color.clear.bevel(kind, theme: theme), model: h.model, theme: theme, size: CGSize(width: 50, height: 20))
        }
        render(WithPage(), model: h.model, theme: theme)
    }

    @Test func sheetsAndPanels() async {
        let h = await filled()
        render(PromptSheet(prompt: Prompt(title: "Choice", message: "m", buttons: ["A", "B"])), model: h.model)
        let text = Prompt(title: "Text", kind: .text(placeholder: "p"), buttons: ["OK", "Cancel"], cancelIndex: 1)
        text.toggleLabel = "Locked"
        render(PromptSheet(prompt: text), model: h.model)
        render(PromptSheet(prompt: Prompt(title: "Date", kind: .date, buttons: ["Set"])), model: h.model)
        let op = RunningOperation(title: "COPY")
        op.progress.totalFiles = 10
        op.progress.doneFiles = 3
        op.progress.current = "file"
        render(ProgressPanel(operation: op), model: h.model)
        render(ProgressPanel(operation: op), model: h.model, theme: .retro)
        render(BackgroundActivity(operation: op), model: h.model)
    }

    @Test func settingsPages() async {
        let h = await filled()
        var c = ROConfig.defaults
        c.fileTypes.custom = [CustomType(pattern: "*.mod", name: "Module", action: "play %f")]
        c.hotDirs = ["~", "/tmp"]
        render(SettingsView(), model: h.model, size: CGSize(width: 760, height: 560))
        render(WithConfig(config: c) { GeneralSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { CopySettingsView(config: $0) }, model: h.model)
        render(WithConfig(config: c) { ListviewSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { DriveSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { HotDirSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { ButtonSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { FileTypeSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { ArchiveSettings(config: $0) }, model: h.model)
        render(WithConfig(config: c) { MenuSettings(config: $0) }, model: h.model)
    }

    @Test func retroScrollerDrawsAndScrolls() async {
        let scroll = ROScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 300))
        let doc = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 3000))
        scroll.documentView = doc
        scroll.retro = true
        #expect(scroll.verticalScroller is RetroScroller)
        scroll.scrollerStyle = .overlay
        #expect(scroll.scrollerStyle == .legacy)
        let window = NSWindow(contentRect: scroll.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = scroll
        scroll.tile()
        scroll.layoutSubtreeIfNeeded()
        let rep = scroll.bitmapImageRepForCachingDisplay(in: scroll.bounds)!
        scroll.cacheDisplay(in: scroll.bounds, to: rep)
        // The slot is grey, the knob is raised.
        #expect(RetroScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) == RetroScroller.width)
        // The GadTools scroller (Classic Amiga) is the same gadget, drawn as in Kickstart 3.1.
        scroll.gadTools = true
        #expect((scroll.verticalScroller as? RetroScroller)?.gadTools == true)
        scroll.cacheDisplay(in: scroll.bounds, to: rep)
        scroll.retro = false
        #expect(!(scroll.verticalScroller is RetroScroller))
        window.contentView = nil
    }
}

/// The MUI register and the GadTools page buttons with a live page binding.
private struct WithPage: View {
    @State var page = PanePage.directory
    var body: some View {
        VStack {
            RetroRegister(page: $page)
            GadToolsPageButtons(page: $page)
        }
    }
}
