import AppKit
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
    /// MUI look: 3D bevels, register tabs, prop-gadget scrollbars (views/Retro.swift).
    var bevels: Bool
    /// The four Workbench pens, for AppKit drawing and bevels.
    var backgroundPen: NSColor
    var shinePen: NSColor
    var shadowPen: NSColor
    var textPen: NSColor
    /// Workbench fill (blue) and a light grey, for the retro images.
    var fillPen: NSColor
    var lightPen: NSColor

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
        backgroundPen: .windowBackgroundColor,
        shinePen: .separatorColor,
        shadowPen: .separatorColor,
        textPen: .labelColor,
        fillPen: .controlAccentColor,
        lightPen: .quaternaryLabelColor)

    /// Amiga Workbench 2 look as in RO's own screenshots: grey, black, white and
    /// blue pens, square buttons, colours measured from docs/amiga.png.
    /// Uses the system monospaced font; a Topaz look-alike can be bundled once
    /// its licence is checked (PLAN.md §3).
    static let retro: Theme = {
        let greyPen = NSColor(srgbRed: 0xAA / 255, green: 0xAA / 255, blue: 0xAA / 255, alpha: 1)
        let grey = Color(nsColor: greyPen)
        let bluePen = NSColor(srgbRed: 0x8B / 255, green: 0x8D / 255, blue: 0xBC / 255, alpha: 1)
        let blue = Color(nsColor: bluePen)
        let lightPen = NSColor(srgbRed: 0xC3 / 255, green: 0xC3 / 255, blue: 0xC3 / 255, alpha: 1)
        let mono = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        return Theme(
            id: "retro",
            listNSFont: mono,
            secondaryForeground: .black,
            problemForeground: Color(red: 0.75, green: 0, blue: 0),
            listFont: .system(size: 12, design: .monospaced),
            infoFont: .system(size: 12, design: .monospaced),
            buttonFont: .system(size: 11, weight: .medium, design: .monospaced),
            statusFont: .system(size: 11, design: .monospaced),
            activeInfoBackground: blue,
            activeInfoForeground: .black,
            inactiveInfoBackground: grey,
            inactiveInfoForeground: .black,
            functionButtonForeground: .black,
            commandButtonForeground: .black,
            directoryForeground: .black,
            fileForeground: .black,
            boldDirectories: false,
            amigaDates: true,
            retroIcons: true,
            fillback: true,
            activeListFrame: Color(red: 0xFF / 255, green: 0xB9 / 255, blue: 0xA6 / 255),
            statusBackground: Color(nsColor: lightPen),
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
            backgroundPen: greyPen,
            shinePen: .white,
            shadowPen: .black,
            textPen: .black,
            fillPen: bluePen,
            lightPen: lightPen)
    }()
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
