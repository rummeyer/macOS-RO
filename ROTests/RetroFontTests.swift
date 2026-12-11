import AppKit
import Testing
@testable import RO

@MainActor
struct RetroFontTests {
    @Test func bundledFontAndLicenceAreInTheApp() {
        #expect(Bundle.main.url(forResource: "Workbench", withExtension: "ttf") != nil)
        #expect(Bundle.main.url(forResource: "Workbench-OFL", withExtension: "txt") != nil)
        #expect(Bundle.main.url(forResource: "XEN", withExtension: "ttf") != nil)
        #expect(Bundle.main.url(forResource: "XEN-PERMISSION", withExtension: "txt") != nil)
    }

    @Test func pixelFontIsRegisteredAndUsedByTheRetroTheme() throws {
        #expect(RetroFont.isAvailable)
        let font = try #require(RetroFont.font())
        #expect(font.fontName == RetroFont.postScriptName)
        #expect(font.isFixedPitch)
        // 8 × 16 points per glyph cell at 16 pt: on the pixel grid.
        #expect(font.maximumAdvancement.width == 8)
        #expect(Theme.retro.listNSFont.fontName == RetroFont.postScriptName)
        // A row of the directory list (20 points) holds a line.
        #expect(font.ascender - font.descender + font.leading <= 20)
    }

    @Test func magicWBHasItsPaletteAndXEN() throws {
        let mwb = Theme.named(.magicwb)
        #expect(XENFont.isAvailable)
        #expect(mwb.listNSFont.fontName == XENFont.postScriptName)
        #expect(mwb.listNSFont.isFixedPitch)
        // A row of the directory list (20 points) holds a line.
        let xen = try #require(XENFont.font())
        #expect(xen.ascender - xen.descender + xen.leading <= 20)
        #expect(mwb.id != Theme.retro.id)  // lists refit their columns on the switch
        #expect(mwb.bevels && mwb.amigaDates && mwb.retroIcons)
        let rgb = { (c: NSColor) in c.usingColorSpace(.sRGB).map { [Int(round($0.redComponent * 255)), Int(round($0.greenComponent * 255)), Int(round($0.blueComponent * 255))] } }
        #expect(rgb(mwb.backgroundPen) == [0x95, 0x95, 0x95])
        #expect(rgb(mwb.fillPen) == [0x3B, 0x67, 0xA2])
        #expect(mwb.fillTextPen == .white)  // white on the dark blue
        #expect(Theme.retro.fillTextPen == nil)
        // MagicWB keeps RO's MUI look; Classic Amiga is Kickstart 3.1 with its default blue.
        #expect(!mwb.gadTools && mwb.fillback && mwb.activeListFrame != nil)
        #expect(Theme.retro.gadTools && !Theme.retro.fillback && Theme.retro.activeListFrame == nil)
        #expect(rgb(Theme.retro.fillPen) == [0x66, 0x88, 0xBB])
        #expect(!Theme.modern.gadTools)
        #expect(Theme.named(.retro).id == Theme.retro.id && Theme.named(.modern).id == Theme.modern.id)
    }

    @Test func alertCentresOnTheWindowInsideTheScreen() {
        let size = NSSize(width: 260, height: 120)
        let o = NSAlert.origin(for: size, centeredOn: NSRect(x: 100, y: 100, width: 800, height: 600), within: nil)
        #expect(o == NSPoint(x: 370, y: 340))
        // A window half off the screen: the alert stays on it.
        let kept = NSAlert.origin(for: size, centeredOn: NSRect(x: -700, y: 0, width: 800, height: 600),
                                  within: NSRect(x: 0, y: 0, width: 1440, height: 900))
        #expect(kept.x == 0)
    }

    @Test func alertAppearsCentredOnAVisibleWindow() {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 150, width: 700, height: 500),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        let alert = NSAlert()
        alert.messageText = "Quit RO?"
        alert.addButton(withTitle: "OK")
        var shown: NSRect?
        let timer = Timer(timeInterval: 0.05, repeats: false) { _ in
            MainActor.assumeIsolated {
                shown = alert.window.isVisible ? alert.window.frame : nil
                NSApp.stopModal(withCode: .alertFirstButtonReturn)
            }
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        alert.runModal(centeredOn: window)
        let frame = try? #require(shown)
        #expect(frame.map { abs($0.midX - window.frame.midX) <= 1 } == true)
        #expect(frame.map { abs($0.midY - window.frame.midY) <= 1 } == true)
    }

    @Test(arguments: ["Workbench", "XEN"])
    func pixelFontCoversLatin1(name: String) throws {
        let font = try #require(name == "XEN" ? XENFont.font() : RetroFont.font())
        let text = "Größe ÄÖÜäöüß éàç ½ © 0123456789"
        var chars = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: chars.count)
        #expect(CTFontGetGlyphsForCharacters(font, &chars, &glyphs, chars.count))
    }

    @Test func aboutPanelCreditsTheFont() {
        let credits = SystemActions.aboutCredits.string
        #expect(credits.contains("Workbench"))
        #expect(credits.contains("SIL Open Font License"))
        #expect(credits.contains("XEN") && credits.contains("Huttenloher"))
    }
}
