import AppKit
import Testing
@testable import RO

@MainActor
struct RetroFontTests {
    @Test func bundledFontAndLicenceAreInTheApp() {
        #expect(Bundle.main.url(forResource: "Workbench", withExtension: "ttf") != nil)
        #expect(Bundle.main.url(forResource: "Workbench-OFL", withExtension: "txt") != nil)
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

    @Test func pixelFontCanBeTurnedOff() {
        let plain = Theme.retro(pixelFont: false)
        #expect(plain.listNSFont.fontName != RetroFont.postScriptName)
        #expect(plain.listNSFont.isFixedPitch)
        #expect(plain.id != Theme.retro.id)  // lists refit their columns on the switch
        #expect(plain.bevels && plain.amigaDates)
        #expect(Theme.retro(pixelFont: true).id == Theme.retro.id)
    }

    @Test func pixelFontCoversLatin1() throws {
        let font = try #require(RetroFont.font())
        let text = "Größe ÄÖÜäöüß éàç ½ © 0123456789"
        var chars = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: chars.count)
        #expect(CTFontGetGlyphsForCharacters(font, &chars, &glyphs, chars.count))
    }

    @Test func aboutPanelCreditsTheFont() {
        let credits = SystemActions.aboutCredits.string
        #expect(credits.contains("Workbench"))
        #expect(credits.contains("SIL Open Font License"))
    }
}
