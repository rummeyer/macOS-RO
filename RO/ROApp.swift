import SwiftUI
import ROCore

@main
struct ROApp: App {
    var body: some Scene {
        Window(ROCore.appName, id: "main") {
            ContentView()
        }
    }
}

struct ContentView: View {
    var body: some View {
        HSplitView {
            Text("Left").frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("Right").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}
