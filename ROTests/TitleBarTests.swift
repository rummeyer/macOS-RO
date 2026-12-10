import AppKit
import SwiftUI
import Testing
@testable import RO

/// The retro title bar's gadgets, clicked with real mouse events.
@MainActor @Suite(.serialized)
struct TitleBarTests {
    private func window() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 300),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        // As WindowChrome sets it up for the retro theme.
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { w.standardWindowButton(b)?.isHidden = true }
        let host = NSHostingView(rootView: VStack(spacing: 0) {
            RetroTitleBar(title: "RO")
            Spacer()
        }.ignoresSafeArea().environment(\.theme, .retro))
        w.contentView = host
        host.layoutSubtreeIfNeeded()
        return w
    }

    /// Clicks at `x` points from the left in the middle of the title bar.
    private func click(_ w: NSWindow, x: CGFloat) {
        let p = NSPoint(x: x, y: w.contentView!.bounds.height - RetroTitleBar.height / 2)
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        // The gadget tracks the mouse itself and picks the release up from the queue.
        NSApp.postEvent(event(.leftMouseUp), atStart: false)
        w.sendEvent(event(.leftMouseDown))
    }

    @Test func zoomGadgetFillsTheScreenAndGoesBack() async throws {
        let w = window()
        w.orderFront(nil)
        defer { w.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(200))
        let before = w.frame
        let full = try #require(w.screen ?? NSScreen.main).visibleFrame
        click(w, x: w.frame.width - 40)
        try await Task.sleep(for: .milliseconds(600))
        #expect(w.frame == full, "zoomed to \(w.frame), usable screen \(full)")
        #expect(WindowZoom.isFull(w))
        // Already full: back to the size before, not "bigger" again.
        click(w, x: w.frame.width - 40)
        try await Task.sleep(for: .milliseconds(600))
        #expect(w.frame == before, "back to \(w.frame), was \(before)")
    }

    @Test func closeGadgetCloses() async throws {
        let w = window()
        w.orderFront(nil)
        try await Task.sleep(for: .milliseconds(200))
        click(w, x: 12)
        try await Task.sleep(for: .milliseconds(300))
        #expect(!w.isVisible)
    }

}
