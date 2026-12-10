import AppKit

extension NSAlert {
    /// Runs the alert centred on `window` while that is on screen; otherwise
    /// where AppKit puts it (the middle of the screen).
    @MainActor @discardableResult
    func runModal(centeredOn window: NSWindow?) -> NSApplication.ModalResponse {
        guard let window, window.isVisible, !window.isMiniaturized else { return runModal() }
        layout()
        let panel = self.window
        let origin = Self.origin(for: panel.frame.size, centeredOn: window.frame,
                                 within: window.screen?.visibleFrame)
        // runModal centres the panel on the screen before it shows it; move it
        // back while it is still hidden, so it appears in place without a jump.
        let keeper = PanelKeeper(panel: panel, origin: origin)
        panel.setFrameOrigin(origin)
        defer { keeper.stop() }
        return runModal()
    }

    /// The origin that centres a panel of `size` on `frame`, kept inside `visible`.
    nonisolated static func origin(for size: NSSize, centeredOn frame: NSRect, within visible: NSRect?) -> NSPoint {
        var p = NSPoint(x: (frame.midX - size.width / 2).rounded(), y: (frame.midY - size.height / 2).rounded())
        if let v = visible {
            p.x = min(max(p.x, v.minX), v.maxX - size.width)
            p.y = min(max(p.y, v.minY), v.maxY - size.height)
        }
        return p
    }
}

/// Puts a hidden panel back to its origin whenever AppKit moves it.
@MainActor
private final class PanelKeeper: NSObject {
    private let panel: NSWindow
    private let origin: NSPoint

    init(panel: NSWindow, origin: NSPoint) {
        self.panel = panel
        self.origin = origin
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: NSWindow.didMoveNotification, object: panel)
    }

    @objc private func moved(_ note: Notification) {
        if !panel.isVisible, panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }

    func stop() { NotificationCenter.default.removeObserver(self) }
}
