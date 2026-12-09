import SwiftUI
import ROCore

@main
struct ROApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window(ROCore.appName, id: "main") {
            MainView()
                .environment(model)
                .environment(\.theme, .modern)
                #if DEBUG
                .onAppear { DebugSnapshot.scheduleIfRequested() }
                #endif
        }
        .defaultSize(width: 1100, height: 720)
        .commands { ROCommands(model: model) }
    }
}

struct ROCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(model.workspace.left.showHidden ? "Hide Hidden Files" : "Show Hidden Files") { model.toggleHidden() }
                .keyboardShortcut(".", modifiers: [.command, .shift])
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
