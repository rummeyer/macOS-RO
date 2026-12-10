import AppKit
import SwiftUI

// The retro theme draws its own Workbench 2 title bar: blue (fill pen) while
// the window is active, grey otherwise, with the close gadget on the left and
// the zoom and depth gadgets on the right. The system title bar is hidden.

/// Hides the system title bar's own drawing; the content's top safe area is
/// set to the height of our title bar, so the panes start right below it.
struct WindowChrome: NSViewRepresentable {
    let custom: Bool
    let barHeight: CGFloat

    func makeNSView(context: Context) -> NSView { ChromeView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard let view = view as? ChromeView else { return }
        view.barHeight = barHeight
        view.custom = custom
    }

    final class ChromeView: NSView {
        var barHeight: CGFloat = 0
        var custom = false { didSet { apply() } }

        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            // Full screen and resizing change the system title bar's height.
            for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
                         NSWindow.didResizeNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.apply() }
                })
            }
            apply()
        }


        private func apply() {
            guard let window else { return }
            if custom {
                window.styleMask.insert(.fullSizeContentView)
            } else {
                window.styleMask.remove(.fullSizeContentView)
            }
            window.titlebarAppearsTransparent = custom
            window.titleVisibility = custom ? .hidden : .visible
            for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(b)?.isHidden = custom
            }
            // The safe area ends below our bar – and, with the content's own
            // padding, not above the end of the (invisible) system title bar,
            // where SwiftUI controls would get no clicks.
            if let content = window.contentView {
                let system = window.frame.height - window.contentLayoutRect.height
                let top = max(barHeight, system - MainView.contentPadding)
                let inset = custom ? top - system : 0
                if content.additionalSafeAreaInsets.top != inset { content.additionalSafeAreaInsets.top = inset }
            }
        }
    }
}

struct RetroTitleBar: View {
    let title: String
    @Environment(\.theme) private var theme
    @Environment(\.appearsActive) private var appearsActive

    static let height: CGFloat = 20

    var body: some View {
        let fill = appearsActive ? Color(nsColor: theme.fillPen) : Color(nsColor: theme.backgroundPen)
        HStack(spacing: 0) {
            Gadget(kind: .close, fill: fill) { $0.close() }
                .help("Close (quits RO)")
            Separator()
            ZStack(alignment: .leading) {
                TitleDragArea()
                Text(verbatim: title)
                    .font(theme.listFont)
                    .foregroundStyle(Color(nsColor: appearsActive ? (theme.fillTextPen ?? theme.textPen) : theme.textPen))
                    .padding(.leading, 6)
                    .allowsHitTesting(false)
            }
            Separator()
            Gadget(kind: .zoom, fill: fill) { WindowZoom.toggle($0) }
                .help("Zoom")
            Separator()
            Gadget(kind: .depth, fill: fill) { $0.miniaturize(nil) }
                .help("Minimize to the Dock")
        }
        .frame(height: Self.height)
        .background(fill)
        .overlay(alignment: .top) { Color(nsColor: theme.shinePen).frame(height: 1) }
        .overlay(alignment: .bottom) { Color(nsColor: theme.shadowPen).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }

    /// Black and white lines between the gadgets.
    private struct Separator: View {
        @Environment(\.theme) private var theme
        var body: some View {
            HStack(spacing: 0) {
                Color(nsColor: theme.shadowPen).frame(width: 1)
                Color(nsColor: theme.shinePen).frame(width: 1)
            }
        }
    }
}

/// The Workbench gadgets, drawn in the theme's pens.
private struct Gadget: View {
    enum Kind { case close, zoom, depth }
    let kind: Kind
    let fill: Color
    let action: (NSWindow) -> Void
    @Environment(\.theme) private var theme
    @State private var pressed = false

    var body: some View {
        Group {
            Canvas { ctx, size in
                let black = Color(nsColor: theme.shadowPen), white = Color(nsColor: theme.shinePen)
                let grey = Color(nsColor: theme.backgroundPen)
                let cx = (size.width / 2).rounded(.down), cy = (size.height / 2).rounded(.down)
                func box(_ r: CGRect, _ inside: Color?) {
                    if let inside { ctx.fill(Path(r), with: .color(inside)) }
                    ctx.stroke(Path(r.insetBy(dx: 0.5, dy: 0.5)), with: .color(black), lineWidth: 1)
                }
                switch kind {
                case .close:
                    box(CGRect(x: cx - 5, y: cy - 5, width: 10, height: 10), nil)
                    ctx.fill(Path(CGRect(x: cx - 2, y: cy - 2, width: 4, height: 4)), with: .color(white))
                    ctx.stroke(Path(CGRect(x: cx - 2.5, y: cy - 2.5, width: 5, height: 5)), with: .color(black), lineWidth: 1)
                case .zoom:
                    box(CGRect(x: cx - 8, y: cy - 5, width: 16, height: 11), nil)
                    box(CGRect(x: cx - 8, y: cy - 5, width: 7, height: 6), white)
                case .depth:
                    box(CGRect(x: cx - 8, y: cy - 6, width: 11, height: 8), grey)
                    box(CGRect(x: cx - 3, y: cy - 2, width: 11, height: 8), white)
                }
            }
            .frame(width: 26)
        }
        .background(fill)
        // Inverted while pressed. (A conditional modifier would replace the
        // click view below in the middle of the click.)
        .overlay { Color.white.blendMode(.difference).opacity(pressed ? 1 : 0).allowsHitTesting(false) }
        // SwiftUI buttons get no clicks in the title bar area; an AppKit view does.
        .overlay { ClickArea(pressed: $pressed, action: action) }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if let w = NSApp.mainWindow { action(w) } }
    }
}

/// Tracks the mouse like a button: pressed while inside, the action on release.
private struct ClickArea: NSViewRepresentable {
    @Binding var pressed: Bool
    let action: (NSWindow) -> Void

    func makeNSView(context: Context) -> ClickView { ClickView() }
    func updateNSView(_ view: ClickView, context: Context) {
        view.onPress = { pressed = $0 }
        view.action = action
    }

    final class ClickView: NSView {
        var onPress: (Bool) -> Void = { _ in }
        var action: (NSWindow) -> Void = { _ in }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            onPress(true)
            var inside = true
            // Pressed while the mouse stays on the gadget, as on the Workbench.
            while let e = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                inside = bounds.contains(convert(e.locationInWindow, from: nil))
                onPress(inside && e.type == .leftMouseDragged)
                if e.type == .leftMouseUp { break }
            }
            onPress(false)
            if inside { action(window) }
        }
    }
}

/// Moves the window when the title is dragged; a double click zooms it.
private struct TitleDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                if let window { WindowZoom.toggle(window) }
            } else {
                window?.performDrag(with: event)
            }
        }
        override var mouseDownCanMoveWindow: Bool { true }
    }
}


/// The zoom gadget: fills the usable screen (without menu bar and Dock), and
/// from there goes back to the size before. NSWindow.zoom does not see a
/// window without a title bar as zoomed, so it would only grow it again.
@MainActor
enum WindowZoom {
    private static var before: [Int: NSRect] = [:]

    static func isFull(_ window: NSWindow) -> Bool {
        guard let screen = window.screen ?? NSScreen.main else { return false }
        let f = window.frame, v = screen.visibleFrame
        return abs(f.minX - v.minX) < 2 && abs(f.minY - v.minY) < 2
            && abs(f.width - v.width) < 2 && abs(f.height - v.height) < 2
    }

    static func toggle(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        if isFull(window) {
            let v = screen.visibleFrame
            var back = before[window.windowNumber]
                ?? NSRect(x: 0, y: 0, width: v.width * 0.75, height: v.height * 0.75)
            if before[window.windowNumber] == nil || !v.intersects(back) {
                back.origin = NSPoint(x: v.midX - back.width / 2, y: v.midY - back.height / 2)
            }
            window.setFrame(back, display: true, animate: true)
        } else {
            before[window.windowNumber] = window.frame
            window.setFrame(screen.visibleFrame, display: true, animate: true)
        }
    }
}
