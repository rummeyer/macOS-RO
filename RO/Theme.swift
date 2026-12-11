import AppKit
import ROCore
import SwiftUI

/// All colours and fonts the views use. Views never hard-code them.
struct Theme: Sendable {
    var id: String
    /// AppKit font for the directory lists.
    var listNSFont: NSFont
    var secondaryForeground: Color
    /// Text that marks a problem (e.g. a clashing name in the RENAME preview).
    var problemForeground: Color
    var listFont: Font
    var infoFont: Font
    var buttonFont: Font
    var statusFont: Font
    var activeInfoBackground: Color
    var activeInfoForeground: Color
    var inactiveInfoBackground: Color
    var inactiveInfoForeground: Color
    var functionButtonForeground: Color
    var commandButtonForeground: Color
    var directoryForeground: Color
    var fileForeground: Color
    var boldDirectories: Bool
    /// Dates and times as on the Amiga ("22.Nov 95", "18:36:54", "Friday 24-Nov-95 00:49").
    var amigaDates: Bool
    /// Workbench images: a drawer for directories, a drive for volumes (RetroIcons).
    var retroIcons: Bool
    /// The active pane's information bar in MUI's "Fillback" raster (fill and background pen).
    var fillback: Bool
    /// MUI's frame around the active listview; nil = none.
    var activeListFrame: Color?
    var statusBackground: Color
    var windowBackground: Color
    var paneBackground: Color
    var showsIcons: Bool
    var buttonBackground: Color
    var buttonPressedBackground: Color
    var buttonBorder: Color
    var buttonBorderWidth: CGFloat
    var buttonCornerRadius: CGFloat
    var buttonVerticalPadding: CGFloat
    var alternatingRows: Bool
    /// nil = follow the system (light/dark).
    var colorScheme: ColorScheme?
    var selectionBackground: Color?
    /// Amiga look: 3D bevels, Workbench title bar, prop-gadget scrollbars (views/Retro.swift).
    var bevels: Bool
    /// With bevels: the Kickstart 3.1 gadgets (Intuition/GadTools) instead of
    /// MUI's – page buttons instead of register tabs, a raised listview, a
    /// GadTools scroller and a ridged string gadget.
    var gadTools: Bool
    /// The four Workbench pens, for AppKit drawing and bevels.
    var backgroundPen: NSColor
    var shinePen: NSColor
    var shadowPen: NSColor
    var textPen: NSColor
    /// Workbench fill (blue) and a light grey, for the retro images.
    var fillPen: NSColor
    var lightPen: NSColor
    /// Text on the fill pen (title bar, selected rows); nil = the normal colours.
    var fillTextPen: NSColor?

    static func named(_ name: ThemeName) -> Theme {
        switch name {
        case .modern: modern
        case .retro: retro
        case .magicwb: magicWB
        }
    }

    static let modern = Theme(
        id: "modern",
        listNSFont: .systemFont(ofSize: 12),
        secondaryForeground: .secondary,
        problemForeground: Color(nsColor: .systemRed),
        listFont: .system(size: 12),
        infoFont: .system(size: 11, weight: .medium),
        buttonFont: .system(size: 11),
        statusFont: .system(size: 11).monospacedDigit(),
        activeInfoBackground: .accentColor,
        activeInfoForeground: .white,
        inactiveInfoBackground: Color(nsColor: .quaternarySystemFill),
        inactiveInfoForeground: .secondary,
        functionButtonForeground: .accentColor,
        commandButtonForeground: .primary,
        directoryForeground: .primary,
        fileForeground: .primary,
        boldDirectories: true,
        amigaDates: false,
        retroIcons: false,
        fillback: false,
        activeListFrame: nil,
        statusBackground: Color(nsColor: .quaternarySystemFill),
        windowBackground: Color(nsColor: .windowBackgroundColor),
        paneBackground: Color(nsColor: .textBackgroundColor),
        showsIcons: true,
        buttonBackground: Color(nsColor: .controlColor),
        buttonPressedBackground: Color(nsColor: .selectedContentBackgroundColor).opacity(0.35),
        buttonBorder: Color(nsColor: .separatorColor),
        buttonBorderWidth: 0.5,
        buttonCornerRadius: 6,
        buttonVerticalPadding: 3,
        alternatingRows: true,
        colorScheme: nil,
        selectionBackground: nil,
        bevels: false,
        gadTools: false,
        backgroundPen: .windowBackgroundColor,
        shinePen: .separatorColor,
        shadowPen: .separatorColor,
        textPen: .labelColor,
        fillPen: .controlAccentColor,
        lightPen: .quaternaryLabelColor)

    /// Classic Amiga: Kickstart 3.1 as it came – the default Workbench palette
    /// (grey, black, white, blue) and the Intuition/GadTools gadgets, no MUI –
    /// with the bundled Topaz-style pixel font (RetroFont), or the system
    /// monospaced font if that cannot be loaded.
    static let retro = amiga(id: "retro", grey: 0xAAAAAA, blue: 0x6688BB, light: 0xC3C3C3,
                             frame: nil, fillText: nil, font: RetroFont.font(), gadTools: true)

    /// MagicWB Amiga: RO's original MUI look in the official MagicWB palette
    /// (grey, dark blue, light grey, pink) with MagicWB's own system font XEN
    /// (XENFont), or the system monospaced font if that cannot be loaded.
    static let magicWB = amiga(id: "magicwb", grey: 0x959595, blue: 0x3B67A2, light: 0xAFAFAF,
                               frame: 0xFFA997, fillText: .white, font: XENFont.font(), gadTools: false)

    private static func pen(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    private static func amiga(id: String, grey greyRGB: Int, blue blueRGB: Int, light lightRGB: Int,
                              frame: Int?, fillText: NSColor?, font pixelNSFont: NSFont?, gadTools: Bool) -> Theme {
        let greyPen = pen(greyRGB)
        let grey = Color(nsColor: greyPen)
        let bluePen = pen(blueRGB)
        let blue = Color(nsColor: bluePen)
        let lightPen = pen(lightRGB)
        let pixel = pixelNSFont.map { Font($0 as CTFont) }
        return Theme(
            id: id,
            listNSFont: pixelNSFont ?? .monospacedSystemFont(ofSize: 12, weight: .regular),
            secondaryForeground: .black,
            problemForeground: Color(red: 0.75, green: 0, blue: 0),
            listFont: pixel ?? .system(size: 12, design: .monospaced),
            infoFont: pixel ?? .system(size: 12, design: .monospaced),
            buttonFont: pixel ?? .system(size: 11, weight: .medium, design: .monospaced),
            statusFont: pixel ?? .system(size: 11, design: .monospaced),
            activeInfoBackground: blue,
            activeInfoForeground: fillText.map { Color(nsColor: $0) } ?? .black,
            inactiveInfoBackground: grey,
            inactiveInfoForeground: .black,
            functionButtonForeground: .black,
            commandButtonForeground: .black,
            directoryForeground: .black,
            fileForeground: .black,
            boldDirectories: false,
            amigaDates: true,
            retroIcons: true,
            fillback: !gadTools,
            activeListFrame: frame.map { Color(nsColor: pen($0)) },
            // GadTools has no light fill; MUI's status text sits on light grey.
            statusBackground: gadTools ? grey : Color(nsColor: lightPen),
            windowBackground: grey,
            paneBackground: grey,
            showsIcons: false,
            buttonBackground: grey,
            buttonPressedBackground: blue,
            buttonBorder: .black,
            buttonBorderWidth: 1,
            buttonCornerRadius: 0,
            buttonVerticalPadding: 2,
            alternatingRows: false,
            colorScheme: .light,
            selectionBackground: blue,
            bevels: true,
            gadTools: gadTools,
            backgroundPen: greyPen,
            shinePen: .white,
            shadowPen: .black,
            textPen: .black,
            fillPen: bluePen,
            lightPen: lightPen,
            fillTextPen: fillText)
    }
}

/// The retro theme's Topaz-style pixel font: "Workbench" by Jens Kutílek
/// (SIL Open Font License 1.1, Resources/Fonts/Workbench-OFL.txt), an Amiga
/// Workbench look-alike on an 8×8 grid with doubled rows, like Workbench's
/// 640×200 screens. Registered for this process on first use.
enum RetroFont {
    /// The variable font's "Touching" instance: pixel rows meet without
    /// scanline gaps, so text looks like solid Amiga pixels.
    static let postScriptName = "WorkbenchTouching-Regular"
    /// 16 pt: a glyph cell of 8 × 16 points, each pixel one point wide and
    /// two high, so the glyphs stay on the pixel grid.
    static let size: CGFloat = 16

    /// Whether the bundled font is registered (checked once per process).
    static let isAvailable: Bool = {
        if let url = Bundle.main.url(forResource: "Workbench", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        // Also true if it was registered before.
        return NSFont(name: postScriptName, size: size) != nil
    }()

    /// The pixel font, or nil if it could not be loaded.
    static func font(size: CGFloat = size) -> NSFont? {
        isAvailable ? NSFont(name: postScriptName, size: size) : nil
    }
}

/// MagicWB's system font XEN by Martin "XEN" Huttenloher (bundled with his
/// permission, Resources/Fonts/XEN-PERMISSION.txt): the 11-pixel XEN/11,
/// converted to TrueType by scripts/amiga-font-to-ttf.py. Its pixels are
/// square (MagicWB was drawn for hires-interlaced screens).
enum XENFont {
    static let postScriptName = "XEN-Regular"
    /// 16.5 pt: each Amiga pixel 1.5 points square, three device pixels on
    /// a Retina screen, about as tall as the Workbench font.
    static let size: CGFloat = 16.5

    static let isAvailable: Bool = {
        if let url = Bundle.main.url(forResource: "XEN", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return NSFont(name: postScriptName, size: size) != nil
    }()

    static func font(size: CGFloat = size) -> NSFont? {
        isAvailable ? NSFont(name: postScriptName, size: size) : nil
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.modern
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
