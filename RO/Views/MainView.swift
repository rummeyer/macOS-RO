import SwiftUI
import ROCore

struct MainView: View {
    /// Space around the window's content.
    static let contentPadding: CGFloat = 8
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Retro: the window's own title bar is hidden; ours is drawn over the
        // top edge and the content starts below it.
        content
            .overlay(alignment: .top) {
                if theme.bevels {
                    RetroTitleBar(title: ROCore.appName)
                        .ignoresSafeArea(.container, edges: .top)
                }
            }
            .background(WindowChrome(custom: theme.bevels, barHeight: RetroTitleBar.height))
    }

    private var content: some View {
        VStack(spacing: 6) {
            HSplitView {
                if model.folded != .left { PaneView(pane: model.workspace.left) }
                if model.folded != .right { PaneView(pane: model.workspace.right) }
            }
            if model.config.general.driveButtons == .active {
                DriveBar(side: nil)
            }
            ButtonBank()
            StatusBar()
        }
        .padding(Self.contentPadding)
        .background(theme.windowBackground)
        .frame(minWidth: 760, minHeight: 520)
        .overlay {
            if let op = model.operations.first(where: { !$0.inBackground }) {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    ProgressPanel(operation: op)
                }
            }
        }
        .onAppear {
            model.openWindowAction = openWindow
            #if DEBUG
            if ProcessInfo.processInfo.environment["RO_SHOW_SETTINGS"] != nil { openSettings() }
            #endif
        }
        .sheet(item: promptBinding) { prompt in
            PromptSheet(prompt: prompt).environment(\.theme, model.theme)
        }
    }

    private var promptBinding: Binding<Prompt?> {
        Binding { model.prompts.first } set: { new in
            if new == nil, let p = model.prompts.first { p.finish(.cancel) }
        }
    }
}

/// RO's status bar: messages, the clock and the bank number. Click = next bank.
struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            model.nextBank()
        } label: {
            // Centred, as RO's status line on the Amiga.
            HStack(spacing: 12) {
                Spacer(minLength: 0)
                if !model.workspace.status.isEmpty {
                    Text(model.workspace.status)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                ForEach(model.operations.filter(\.inBackground), id: \.id) { op in
                    BackgroundActivity(operation: op)
                }
                ClockText(settings: model.config.general.clock)
                if model.config.general.clock.memory {
                    MemoryText()
                }
                if model.banks.count > 1 {
                    Text("Bank \(model.bank + 1)/\(model.banks.count)")
                }
                Spacer(minLength: 0)
            }
            .font(theme.statusFont)
            .foregroundStyle(theme.inactiveInfoForeground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(theme.statusBackground, in: .rect(cornerRadius: theme.buttonCornerRadius))
            .bevel(.recessed, theme: theme)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Click to switch the button bank (⌥⇥)")
    }
}

/// Free memory, like the Workbench memory display RO showed in its status line.
struct MemoryText: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            if let free = SystemMemory.available() {
                Text("\(Format.bytes(free)) free memory")
            }
        }
    }
}

struct ClockText: View {
    let settings: ClockSettings
    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.periodic(from: .now, by: settings.seconds ? 1 : 10)) { ctx in
            Text(format(ctx.date))
        }
    }

    private func format(_ date: Date) -> String {
        if theme.amigaDates {
            return Format.amigaClock(date, day: settings.day, date: settings.date, time: settings.time,
                                     seconds: settings.seconds)
        }
        var style = Date.FormatStyle()
        if settings.day { style = style.weekday(.abbreviated) }
        if settings.date { style = style.day().month(.abbreviated).year() }
        if settings.time {
            style = style.hour().minute()
            if settings.seconds { style = style.second() }
        }
        return settings.day || settings.date || settings.time ? date.formatted(style) : ""
    }
}
