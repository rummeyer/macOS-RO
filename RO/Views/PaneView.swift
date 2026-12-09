import SwiftUI
import ROCore

struct PaneView: View {
    @Bindable var pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    private var isActive: Bool { model.workspace.activeSide == pane.side }

    var body: some View {
        VStack(spacing: 4) {
            Picker("Page", selection: $pane.page) {
                Text("Directory").tag(PanePage.directory)
                Text("Buffers").tag(PanePage.buffers)
                Text("Volumes").tag(PanePage.volumes)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            InfoBar(text: pane.infoText, isActive: isActive, isLoading: pane.isLoading) {
                model.activate(pane.side)
                model.parent(pane.side)
            }

            Group {
                switch pane.page {
                case .directory: FileTable(pane: pane, model: model, theme: theme, columns: model.config.panes[pane.side].columns)
                case .buffers: BuffersList(pane: pane)
                case .volumes: VolumesList(pane: pane)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PathField(pane: pane)
            if model.config.general.driveButtons == .normal {
                DriveBar(side: pane.side)
            }
        }
        .frame(minWidth: 300)
        .padding(.horizontal, 2)
    }
}

struct InfoBar: View {
    let text: String
    let isActive: Bool
    let isLoading: Bool
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            HStack {
                Text(text).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                if isLoading { ProgressView().controlSize(.mini) }
            }
            .font(theme.infoFont)
            .foregroundStyle(isActive ? theme.activeInfoForeground : theme.inactiveInfoForeground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity)
            .background(isActive ? theme.activeInfoBackground : theme.inactiveInfoBackground, in: .rect(cornerRadius: 5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Click for the parent directory")
    }
}

struct PathField: View {
    let pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var text = ""

    var body: some View {
        TextField("Path", text: $text)
            .textFieldStyle(.roundedBorder)
            .font(theme.listFont.monospaced())
            .onSubmit {
                model.activate(pane.side)
                if !model.enterPath(pane.side, text) { sync() }
            }
            .onAppear(perform: sync)
            .onChange(of: pane.url) { sync() }
    }

    private func sync() {
        text = pane.url.map { Format.path($0) } ?? ""
    }
}
