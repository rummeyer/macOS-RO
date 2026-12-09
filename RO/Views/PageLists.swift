import SwiftUI
import ROCore

/// Buffers page: the path history of a pane.
struct BuffersList: View {
    let pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var selection: URL?

    var body: some View {
        List(pane.history, id: \.self, selection: $selection) { url in
            Text(Format.path(url)).font(theme.listFont)
        }
        .contextMenu(forSelectionType: URL.self) { _ in } primaryAction: { urls in
            if let url = urls.first { model.go(pane.side, to: url) }
        }
    }
}

/// Volumes page: mounted volumes.
struct VolumesList: View {
    let pane: Pane
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var selection: URL?

    private var volumes: [VolumeInfo] {
        _ = model.volumesVersion // refresh on mount/unmount
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? [])
            .compactMap(VolumeInfo.of)
    }

    var body: some View {
        List(volumes, id: \.url, selection: $selection) { v in
            HStack {
                Image(nsImage: NSWorkspace.shared.icon(forFile: v.url.path)).resizable().frame(width: 16, height: 16)
                Text(v.name)
                Spacer()
                Text("\(v.percentFull)%  \(Format.bytes(v.available)) free").foregroundStyle(.secondary)
            }
            .font(theme.listFont)
        }
        .contextMenu(forSelectionType: URL.self) { _ in } primaryAction: { urls in
            if let url = urls.first { model.go(pane.side, to: url) }
        }
    }
}
