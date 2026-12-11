import SwiftUI
import ROCore

/// RO's 3 × 8 grid of command buttons for the current bank.
struct ButtonBank: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    static let columns = 8
    static let rows = 3

    var body: some View {
        let bank = model.banks[model.bank]
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<Self.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<Self.columns, id: \.self) { col in
                        let i = row * Self.columns + col
                        BankButton(config: i < bank.count ? bank[i] : nil)
                    }
                }
            }
        }
    }
}

struct BankButton: View {
    let config: ButtonConfig?
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var dropTargeted = false

    var body: some View {
        if let config {
            Button {
                model.run(config.action)
                model.focusActivePane()
            } label: {
                UnderlinedLabel(label: config.parsedLabel)
                    .font(theme.buttonFont)
                    .foregroundStyle(isFunction ? theme.functionButtonForeground : theme.commandButtonForeground)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ThemedButtonStyle(highlighted: dropTargeted))
            .help(helpText(config))
            // Files dropped on a button: it runs on them (as in MorphOS RO).
            .dropDestination(for: URL.self) { urls, _ in
                let files = urls.filter(\.isFileURL)
                guard !files.isEmpty else { return false }
                Task {
                    await model.runDropped(config.action, files: files)
                    model.focusActivePane()
                }
                return true
            } isTargeted: { dropTargeted = $0 }
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        }
    }

    private var isFunction: Bool {
        if case .function = config?.action { return true }
        return false
    }

    private func helpText(_ c: ButtonConfig) -> String {
        switch c.action {
        case .function(let f): f.uppercased()
        case .command(let cmd): cmd
        case .none: ""
        }
    }
}

/// A label with RO's underlined shortcut letter.
struct UnderlinedLabel: View {
    let label: ButtonLabel

    var body: some View {
        if label.underlineIndex != nil {
            Text(label.before) + Text(label.underlined).underline() + Text(label.after)
        } else {
            Text(label.text)
        }
    }
}

/// Button look taken from the theme.
struct ThemedButtonStyle: ButtonStyle {
    /// Drawn as pressed without a click, e.g. while files are dragged over it.
    var highlighted = false
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed || highlighted
        let label = configuration.label
            .lineLimit(1)
            // Amiga buttons keep their text close to the edges.
            .padding(.horizontal, theme.bevels ? 2 : 6)
            .padding(.vertical, theme.buttonVerticalPadding)
            .frame(maxWidth: .infinity)
        if theme.bevels {
            // MUI button: raised bevel, recessed while pressed.
            label
                .offset(x: isPressed ? 1 : 0, y: isPressed ? 1 : 0)
                .background(isPressed ? theme.buttonPressedBackground : theme.buttonBackground)
                .bevel(isPressed ? .recessed : .raised, theme: theme)
                .contentShape(.rect)
        } else {
            label
                .background(isPressed ? theme.buttonPressedBackground : theme.buttonBackground,
                            in: .rect(cornerRadius: theme.buttonCornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: theme.buttonCornerRadius)
                        .strokeBorder(theme.buttonBorder, lineWidth: theme.buttonBorderWidth)
                }
                .contentShape(.rect)
        }
    }
}

/// Drive buttons: fast access to configured directories.
struct DriveBar: View {
    /// The pane below which the bar sits; nil for one bar across the window.
    let side: Side?
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.config.drives.enumerated()), id: \.offset) { _, drive in
                Button {
                    model.drive(drive, under: side ?? model.workspace.activeSide)
                } label: {
                    let label = Text(drive.label).font(theme.buttonFont)
                    Group {
                        if model.config.general.driveIcons {
                            // The icon only where the whole label still fits.
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 3) { DriveIcon(path: drive.path); label }
                                label
                            }
                        } else {
                            label
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(ThemedButtonStyle())
                .help(drive.path)
            }
        }
    }
}

/// The icon on a drive button: the Finder's icon of the folder or volume in
/// the Mac look; in the Amiga looks a Workbench drive for a volume (or /)
/// and a drawer for any other folder.
struct DriveIcon: View {
    let path: String
    @Environment(\.theme) private var theme

    var body: some View {
        let url = PathResolver.expand(path, relativeTo: nil)
        Image(nsImage: theme.retroIcons ? retroImage(url) : NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(theme.retroIcons ? .none : .high)
            .aspectRatio(contentMode: .fit)
            .frame(width: theme.retroIcons ? 16 : 14, height: theme.retroIcons ? 7 : 14)
            .accessibilityHidden(true)
    }

    private func retroImage(_ url: URL) -> NSImage {
        let isVolume = (try? url.resourceValues(forKeys: [.isVolumeKey]).isVolume) ?? false
        return isVolume || url.path == "/" ? RetroIcons.volume(theme) : RetroIcons.drawer(theme)
    }
}
