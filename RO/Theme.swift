import AppKit
import SwiftUI

/// All colours and fonts the views use. Views never hard-code them.
struct Theme: Sendable {
    var id: String
    /// AppKit font for the directory lists.
    var listNSFont: NSFont
    var secondaryForeground: Color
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
    var windowBackground: Color
    var paneBackground: Color
    var showsIcons: Bool

    static let modern = Theme(
        id: "modern",
        listNSFont: .systemFont(ofSize: 12),
        secondaryForeground: .secondary,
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
        windowBackground: Color(nsColor: .windowBackgroundColor),
        paneBackground: Color(nsColor: .textBackgroundColor),
        showsIcons: true)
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
