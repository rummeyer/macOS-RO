import AppKit
import SwiftUI
import ROCore

// The Amiga looks: 3D bevels in the shine (white) and shadow (black) pens and
// prop-gadget scrollbars with arrow buttons – in MUI's style (register tabs,
// recessed scroller) or, with `theme.gadTools`, Kickstart 3.1's
// Intuition/GadTools style (page buttons, raised scroller, ridged fields).
// Everything here only draws when `theme.bevels` is on.

enum BevelKind {
    /// Light top-left, dark bottom-right: buttons, groups.
    case raised
    /// Dark top-left, light bottom-right: listviews, text fields, pressed buttons.
    case recessed
    /// A raised group whose top edge is drawn by the register tabs above it.
    case raisedOpenTop
    /// Kickstart 3.1 string gadget: a raised bevel around a recessed one.
    case ridge
}

struct BevelBorder: View {
    let kind: BevelKind
    @Environment(\.theme) private var theme

    var body: some View {
        if kind == .ridge {
            ZStack {
                BevelBorder(kind: .raised)
                BevelBorder(kind: .recessed).padding(1)
            }
        } else {
            edges
        }
    }

    private var edges: some View {
        Canvas { ctx, size in
            let shine = Color(nsColor: theme.shinePen), shadow = Color(nsColor: theme.shadowPen)
            let (topLeft, bottomRight) = kind == .recessed ? (shadow, shine) : (shine, shadow)
            let w = size.width, h = size.height
            var tl = Path()
            tl.move(to: CGPoint(x: 0.5, y: h - 0.5))
            tl.addLine(to: CGPoint(x: 0.5, y: kind == .raisedOpenTop ? 0 : 0.5))
            if kind != .raisedOpenTop { tl.addLine(to: CGPoint(x: w - 0.5, y: 0.5)) }
            ctx.stroke(tl, with: .color(topLeft), lineWidth: 1)
            var br = Path()
            br.move(to: CGPoint(x: w - 0.5, y: kind == .raisedOpenTop ? 0 : 0.5))
            br.addLine(to: CGPoint(x: w - 0.5, y: h - 0.5))
            br.addLine(to: CGPoint(x: 0.5, y: h - 0.5))
            ctx.stroke(br, with: .color(bottomRight), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// Draws a MUI bevel around the view when the theme has bevels.
    func bevel(_ kind: BevelKind, theme: Theme) -> some View {
        overlay { if theme.bevels { BevelBorder(kind: kind) } }
    }
}

// MARK: - Register

/// MUI register tabs: chamfered tabs, the active one taller and open towards
/// the group below it.
struct RetroRegister: View {
    @Binding var page: PanePage
    @Environment(\.theme) private var theme

    private static let pages: [(PanePage, LocalizedStringKey)] = [
        (.directory, "Directory"), (.buffers, "Buffers"), (.volumes, "Volumes"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.pages, id: \.0) { p, title in
                let active = p == page
                Button { page = p } label: {
                    Text(title)
                        .font(theme.buttonFont)
                        .foregroundStyle(Color(nsColor: theme.textPen))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, active ? 0 : 3)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .background { RetroTab(active: active) }
            }
        }
        .frame(height: 21)
    }
}

/// Kickstart 3.1 has no register tabs: three GadTools buttons choose the
/// page, the current one pressed in (recessed, fill pen) like a toggle.
struct GadToolsPageButtons: View {
    @Binding var page: PanePage
    @Environment(\.theme) private var theme

    private static let pages: [(PanePage, LocalizedStringKey)] = [
        (.directory, "Directory"), (.buffers, "Buffers"), (.volumes, "Volumes"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Self.pages, id: \.0) { p, title in
                let active = p == page
                Button { page = p } label: {
                    Text(title)
                        .font(theme.buttonFont)
                        .foregroundStyle(Color(nsColor: active ? theme.fillTextPen ?? theme.textPen : theme.textPen))
                        .lineLimit(1)
                        .padding(.vertical, theme.buttonVerticalPadding)
                        .frame(maxWidth: .infinity)
                        .offset(x: active ? 1 : 0, y: active ? 1 : 0)
                        .background(Color(nsColor: active ? theme.fillPen : theme.backgroundPen))
                        .bevel(active ? .recessed : .raised, theme: theme)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

private struct RetroTab: View {
    let active: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top: CGFloat = active ? 0.5 : 3.5, c: CGFloat = 4
            var outline = Path()
            outline.move(to: CGPoint(x: 0.5, y: h))
            outline.addLine(to: CGPoint(x: 0.5, y: top + c))
            outline.addLine(to: CGPoint(x: c, y: top))
            outline.addLine(to: CGPoint(x: w - c, y: top))
            outline.addLine(to: CGPoint(x: w - 0.5, y: top + c))
            outline.addLine(to: CGPoint(x: w - 0.5, y: h))
            ctx.fill(outline, with: .color(Color(nsColor: theme.backgroundPen)))

            var left = Path()
            left.move(to: CGPoint(x: 0.5, y: h))
            left.addLine(to: CGPoint(x: 0.5, y: top + c))
            left.addLine(to: CGPoint(x: c, y: top))
            left.addLine(to: CGPoint(x: w - c, y: top))
            ctx.stroke(left, with: .color(Color(nsColor: theme.shinePen)), lineWidth: 1)
            var right = Path()
            right.move(to: CGPoint(x: w - c, y: top))
            right.addLine(to: CGPoint(x: w - 0.5, y: top + c))
            right.addLine(to: CGPoint(x: w - 0.5, y: h))
            ctx.stroke(right, with: .color(Color(nsColor: theme.shadowPen)), lineWidth: 1)
            if !active {
                // The top edge of the group below.
                var bottom = Path()
                bottom.move(to: CGPoint(x: 0, y: h - 0.5))
                bottom.addLine(to: CGPoint(x: w, y: h - 0.5))
                ctx.stroke(bottom, with: .color(Color(nsColor: theme.shinePen)), lineWidth: 1)
            }
        }
    }
}

// MARK: - Scroll views

/// A scroll view that uses MUI scrollbars while the theme asks for them.
final class ROScrollView: NSScrollView {
    var retro = false {
        didSet {
            guard retro != oldValue else { return }
            installScroller()
        }
    }
    /// Kickstart 3.1's GadTools scroller instead of MUI's prop gadget.
    var gadTools = false {
        didSet {
            guard let scroller = verticalScroller as? RetroScroller, scroller.gadTools != gadTools else { return }
            scroller.gadTools = gadTools
            scroller.needsDisplay = true
        }
    }
    /// The theme's background pen for the MUI scrollbar's slot.
    var retroBackground: NSColor = Theme.retro.backgroundPen {
        didSet {
            guard let scroller = verticalScroller as? RetroScroller, scroller.background != retroBackground else { return }
            scroller.background = retroBackground
            scroller.needsDisplay = true
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        hasVerticalScroller = true
        borderType = .noBorder
        drawsBackground = false
        installScroller()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The system resets the style when the user changes the scroll bar
    /// preference; MUI scrollbars stay.
    override var scrollerStyle: NSScroller.Style {
        get { super.scrollerStyle }
        set { super.scrollerStyle = retro ? .legacy : newValue }
    }

    private func installScroller() {
        if retro {
            let scroller = RetroScroller()
            scroller.background = retroBackground
            scroller.gadTools = gadTools
            verticalScroller = scroller
            autohidesScrollers = false
            scrollerStyle = .legacy
        } else {
            verticalScroller = NSScroller()
            autohidesScrollers = true
            scrollerStyle = NSScroller.preferredScrollerStyle
        }
        tile()
    }
}

/// MUI's prop gadget: a recessed slot with a raised knob, and the up and
/// down arrow buttons below it. With `gadTools`, Kickstart 3.1's GadTools
/// scroller: a raised container with a narrower raised knob and pixel arrows.
final class RetroScroller: NSScroller {
    static let width: CGFloat = 16
    private static let arrowLength: CGFloat = 15

    /// Theme pens; the background follows the theme, the rest is black and white.
    var background = Theme.retro.backgroundPen
    var gadTools = false
    private let shinePen = Theme.retro.shinePen
    private let shadowPen = Theme.retro.shadowPen
    private let text = Theme.retro.textPen
    private let fillPen = Theme.retro.fillPen
    private var pressedArrow: Int?

    override class var isCompatibleWithOverlayScrollers: Bool { false }

    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat {
        width
    }

    override var isFlipped: Bool { true }

    // When the value changes AppKit only invalidates the old and new rects
    // of *its* knob, which differ from the MUI knob (arrows below the slot,
    // other insets) – the rest of the old knob stayed on screen as a smear.
    // Always redraw the whole gadget, and let the system draw nothing.
    override func setNeedsDisplay(_ invalidRect: NSRect) {
        super.setNeedsDisplay(bounds)
    }

    override func drawKnob() {}
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    // MARK: Geometry (vertical only; RO's lists don't scroll sideways)

    private var slotRect: NSRect {
        NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - 2 * Self.arrowLength))
    }

    private func arrowRect(_ i: Int) -> NSRect {
        NSRect(x: 0, y: bounds.height - CGFloat(2 - i) * Self.arrowLength, width: bounds.width, height: Self.arrowLength)
    }

    /// The knob's track inside the slot's frame.
    private var track: NSRect {
        slotRect.insetBy(dx: gadTools ? 3 : 2, dy: 2)
    }

    private var knobRect: NSRect {
        let slot = track
        guard isEnabled, knobProportion < 1 else { return slot }
        let length = max(12, slot.height * knobProportion)
        let y = slot.minY + (slot.height - length) * doubleValue
        return NSRect(x: slot.minX, y: y, width: slot.width, height: length)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        background.setFill()
        bounds.fill()
        bevel(slotRect, raised: gadTools)
        bevel(knobRect, raised: true)
        for i in 0..<2 {
            let r = arrowRect(i)
            if gadTools && pressedArrow == i {
                fillPen.setFill()
                r.fill()
            }
            bevel(r, raised: pressedArrow != i)
            if gadTools {
                pixelArrow(in: r, up: i == 0, pressed: pressedArrow == i)
            } else {
                triangle(in: r.insetBy(dx: 4, dy: 4), up: i == 0)
            }
        }
    }

    private func bevel(_ r: NSRect, raised: Bool) {
        guard r.width > 1, r.height > 1 else { return }
        let a = NSPoint(x: r.minX + 0.5, y: r.maxY - 0.5), b = NSPoint(x: r.minX + 0.5, y: r.minY + 0.5)
        let c = NSPoint(x: r.maxX - 0.5, y: r.minY + 0.5), d = NSPoint(x: r.maxX - 0.5, y: r.maxY - 0.5)
        let topLeft = NSBezierPath(); topLeft.move(to: a); topLeft.line(to: b); topLeft.line(to: c)
        let bottomRight = NSBezierPath(); bottomRight.move(to: c); bottomRight.line(to: d); bottomRight.line(to: a)
        (raised ? shinePen : shadowPen).setStroke(); topLeft.stroke()
        (raised ? shadowPen : shinePen).setStroke(); bottomRight.stroke()
    }

    /// Intuition's arrow image: a stepped triangle, 7 pixels wide, each row
    /// two points high like the pixel font.
    private func pixelArrow(in r: NSRect, up: Bool, pressed: Bool) {
        let x = (r.midX - 3.5).rounded(.down) + (pressed ? 1 : 0)
        let y = (r.midY - 4).rounded(.down) + (pressed ? 1 : 0)
        text.setFill()
        for i in 0..<4 {
            let row = up ? i : 3 - i
            NSRect(x: x + CGFloat(3 - i), y: y + CGFloat(row * 2), width: CGFloat(2 * i + 1), height: 2).fill()
        }
    }

    private func triangle(in r: NSRect, up: Bool) {
        let p = NSBezierPath()
        let size = min(r.width, r.height)
        let box = NSRect(x: r.midX - size / 2, y: r.midY - size / 3, width: size, height: size * 2 / 3)
        if up {
            p.move(to: NSPoint(x: box.minX, y: box.maxY)); p.line(to: NSPoint(x: box.midX, y: box.minY)); p.line(to: NSPoint(x: box.maxX, y: box.maxY))
        } else {
            p.move(to: NSPoint(x: box.minX, y: box.minY)); p.line(to: NSPoint(x: box.midX, y: box.maxY)); p.line(to: NSPoint(x: box.maxX, y: box.minY))
        }
        p.close()
        text.setFill()
        p.fill()
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let scroll = superview as? NSScrollView else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let i = (0..<2).first(where: { arrowRect($0).contains(point) }) {
            repeatWhilePressed(arrow: i) { [weak self] in self?.scroll(scroll, by: (i == 0 ? -1 : 1) * Self.line(scroll)) }
        } else if knobRect.contains(point) {
            dragKnob(scroll, from: point)
        } else if slotRect.contains(point) {
            let page = max(Self.line(scroll), scroll.contentView.bounds.height - Self.line(scroll))
            let up = point.y < knobRect.minY
            repeatWhilePressed(arrow: nil) { [weak self] in
                guard let self else { return }
                let now = self.convert(self.window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
                // Stop paging once the knob reaches the mouse.
                if up ? now.y < self.knobRect.minY : now.y > self.knobRect.maxY {
                    self.scroll(scroll, by: up ? -page : page)
                }
            }
        }
    }

    private static func line(_ scroll: NSScrollView) -> CGFloat {
        (scroll.documentView as? NSTableView)?.rowHeight ?? 20
    }

    private func scroll(_ scroll: NSScrollView, by delta: CGFloat) {
        let clip = scroll.contentView
        let maxY = max(0, (scroll.documentView?.frame.height ?? 0) - clip.bounds.height)
        let y = min(maxY, max(0, clip.bounds.origin.y + delta))
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
        scroll.reflectScrolledClipView(clip)
    }

    /// Runs `step` now and then repeatedly until the mouse button goes up.
    private func repeatWhilePressed(arrow: Int?, _ step: @escaping () -> Void) {
        pressedArrow = arrow
        needsDisplay = true
        step()
        NSEvent.startPeriodicEvents(afterDelay: 0.35, withPeriod: 0.05)
        defer {
            NSEvent.stopPeriodicEvents()
            pressedArrow = nil
            needsDisplay = true
        }
        while let e = window?.nextEvent(matching: [.leftMouseUp, .periodic]), e.type != .leftMouseUp {
            step()
        }
    }

    private func dragKnob(_ scroll: NSScrollView, from start: NSPoint) {
        let grab = start.y - knobRect.minY
        while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]), e.type != .leftMouseUp {
            let p = convert(e.locationInWindow, from: nil)
            let slot = track
            let travel = slot.height - knobRect.height
            guard travel > 0 else { continue }
            let value = min(1, max(0, (p.y - grab - slot.minY) / travel))
            let clip = scroll.contentView
            let maxY = max(0, (scroll.documentView?.frame.height ?? 0) - clip.bounds.height)
            clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: value * maxY))
            scroll.reflectScrolledClipView(clip)
        }
    }
}

// MARK: - Fillback

/// MUI's "Fillback" raster: fill and background pen in a checkerboard, one
/// Amiga pixel (one point) each – the active listview's information bar.
struct FillbackRaster: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(nsColor: theme.backgroundPen)))
            var dots = Path()
            for y in 0..<Int(size.height.rounded(.up)) {
                for x in stride(from: y % 2, to: Int(size.width.rounded(.up)), by: 2) {
                    dots.addRect(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
            ctx.fill(dots, with: .color(Color(nsColor: theme.fillPen)))
        }
        .allowsHitTesting(false)
    }
}
