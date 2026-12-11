import SwiftUI
import ROCore

struct PaneView: View {
    @Bindable var pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    private var isActive: Bool { model.workspace.activeSide == pane.side }

    var body: some View {
        VStack(spacing: 0) {
            if theme.gadTools {
                GadToolsPageButtons(page: $pane.page)
                group.padding(.top, 4)
            } else if theme.bevels {
                RetroRegister(page: $pane.page)
                group.padding(4).bevel(.raisedOpenTop, theme: theme)
            } else {
                Picker("Page", selection: $pane.page) {
                    Text("Directory").tag(PanePage.directory)
                    Text("Buffers").tag(PanePage.buffers)
                    Text("Volumes").tag(PanePage.volumes)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.bottom, 4)
                group
            }
            if model.config.general.driveButtons == .normal {
                DriveBar(side: pane.side).padding(.top, 4)
            }
        }
        .frame(minWidth: 300)
        .padding(.horizontal, 2)
    }

    /// Information bar, listview and path field (in the retro theme: the
    /// register's group).
    private var group: some View {
        VStack(spacing: 4) {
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
            .padding(theme.bevels ? 1 : 0)
            .overlay {
                // MUI marks the active listview with a frame inside its bevel.
                if isActive, let frame = theme.activeListFrame {
                    Rectangle().strokeBorder(frame, lineWidth: 1).padding(1).allowsHitTesting(false)
                }
            }
            // A GadTools listview stands out; MUI's is set in.
            .bevel(theme.gadTools ? .raised : .recessed, theme: theme)

            PathField(pane: pane)
        }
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
            .background {
                if isActive && theme.fillback {
                    FillbackRaster()
                } else {
                    (isActive ? theme.activeInfoBackground : theme.inactiveInfoBackground)
                        .clipShape(.rect(cornerRadius: theme.bevels ? 0 : 5))
                }
            }
            .bevel(.recessed, theme: theme)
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
    @FocusState private var focused: Bool

    var body: some View {
        field
            .focused($focused)
            .font(theme.listFont.monospaced())
            .onSubmit {
                model.activate(pane.side)
                if !model.enterPath(pane.side, text) { sync() }
            }
            .onAppear(perform: sync)
            .onChange(of: pane.url) { sync() }
            // Leaving the field without Return shows the pane's directory again.
            .onChange(of: focused) { if !focused { sync() } }
    }

    @ViewBuilder private var field: some View {
        if theme.bevels {
            // String gadget in the background pen: recessed in MUI,
            // ridged in Kickstart 3.1.
            TextField("Path", text: $text)
                .textFieldStyle(.plain)
                .foregroundStyle(Color(nsColor: theme.textPen))
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
                .padding(theme.gadTools ? 1 : 0)
                .background(Color(nsColor: theme.backgroundPen))
                .bevel(theme.gadTools ? .ridge : .recessed, theme: theme)
        } else {
            TextField("Path", text: $text).textFieldStyle(.roundedBorder)
        }
    }

    private func sync() {
        text = pane.displayPath
    }
}
