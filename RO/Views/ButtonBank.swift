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
            .buttonStyle(ThemedButtonStyle())
            .help(helpText(config))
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
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .lineLimit(1)
            // Amiga buttons keep their text close to the edges.
            .padding(.horizontal, theme.bevels ? 2 : 6)
            .padding(.vertical, theme.buttonVerticalPadding)
            .frame(maxWidth: .infinity)
        if theme.bevels {
            // MUI button: raised bevel, recessed while pressed.
            label
                .offset(x: configuration.isPressed ? 1 : 0, y: configuration.isPressed ? 1 : 0)
                .background(configuration.isPressed ? theme.buttonPressedBackground : theme.buttonBackground)
                .bevel(configuration.isPressed ? .recessed : .raised, theme: theme)
                .contentShape(.rect)
        } else {
            label
                .background(configuration.isPressed ? theme.buttonPressedBackground : theme.buttonBackground,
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
                    Text(drive.label).font(theme.buttonFont).frame(maxWidth: .infinity)
                }
                .buttonStyle(ThemedButtonStyle())
                .help(drive.path)
            }
        }
    }
}
