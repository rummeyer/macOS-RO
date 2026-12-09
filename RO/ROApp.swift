import SwiftUI
import ROCore

@main
struct ROApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window(ROCore.appName, id: "main") {
            MainView()
                .environment(model)
                .environment(\.theme, model.theme)
                #if DEBUG
                .onAppear { DebugSnapshot.scheduleIfRequested() }
                #endif
        }
        .defaultSize(width: 1100, height: 760)
        .commands { ROCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
        }

        Window("Output", id: "output") {
            OutputWindow()
                .environment(model)
                .environment(\.theme, model.theme)
        }
        .defaultSize(width: 640, height: 320)
        .keyboardShortcut("o", modifiers: [.command, .shift])
        .restorationBehavior(.disabled)
    }
}

struct ROCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .appSettings) {
            Button("Open Config File") { model.openConfigFile() }
                .keyboardShortcut(",", modifiers: [.command, .option])
            Button("Reveal Config File in Finder") { model.revealConfigFile() }
            Button("Reload Config") { model.loadConfig() }
                .keyboardShortcut("r", modifiers: [.command, .option])
        }
        CommandGroup(after: .sidebar) {
            Button(model.workspace.left.showHidden ? "Hide Hidden Files" : "Show Hidden Files") { model.toggleHidden() }
                .keyboardShortcut(".", modifiers: [.command, .shift])
            Divider()
            Button("Next Button Bank") { model.nextBank() }
                .keyboardShortcut("]", modifiers: .command)
            Button("Previous Button Bank") { model.previousBank() }
                .keyboardShortcut("[", modifiers: .command)
            Divider()
        }
        CommandMenu("Go") {
            Button("Parent") { model.parent(model.workspace.activeSide) }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Button("Root") { model.root(model.workspace.activeSide) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .shift])
            Button("Home") { model.go(model.workspace.activeSide, to: FileManager.default.homeDirectoryForCurrentUser) }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            Divider()
            Button("Reload") { model.reload(model.workspace.activeSide) }
                .keyboardShortcut("r", modifiers: .command)
            Button("Update All") { model.reloadBoth() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Divider()
            Button("Switch Active Pane") { model.switchActive() }
                .keyboardShortcut(.tab, modifiers: .control)
        }
    }
}
