import SwiftUI
import ROCore

struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 6) {
            HSplitView {
                PaneView(pane: model.workspace.left)
                PaneView(pane: model.workspace.right)
            }
            StatusBar()
        }
        .padding(8)
        .background(theme.windowBackground)
        .frame(minWidth: 760, minHeight: 480)
    }
}

struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        HStack {
            Text(model.workspace.status.isEmpty ? " " : model.workspace.status)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(ctx.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute()))
            }
        }
        .font(theme.statusFont)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(theme.inactiveInfoBackground, in: .rect(cornerRadius: 6))
    }
}
