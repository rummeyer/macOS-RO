#if DEBUG
import AppKit

/// Debug builds only: `RO_SNAPSHOT=/path/to.png` writes a picture of the main
/// window after `RO_SNAPSHOT_DELAY` seconds (default 2), so the UI can be
/// checked without screen-recording permission. `scripts/screenshots.sh`
/// uses it for the README and website pictures.
enum DebugSnapshot {
    @MainActor
    static func scheduleIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["RO_SNAPSHOT"] else { return }
        let delay = Double(env["RO_SNAPSHOT_DELAY"] ?? "") ?? 2
        // RO_SNAPSHOT_ACTIVE: bring RO to the front just before, so the picture
        // shows the active window (for the website and README screenshots).
        // RO_SNAPSHOT_SIZE=1100x720: the main window's size in points.
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay - 0.7)) {
            if env["RO_SNAPSHOT_ACTIVE"] != nil { NSApp.activate(ignoringOtherApps: true) }
            let size = (env["RO_SNAPSHOT_SIZE"] ?? "").split(separator: "x").compactMap { Double($0) }
            if size.count == 2, let window = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue == "main" })
                ?? NSApp.mainWindow {
                window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: size[0], height: size[1])),
                                display: true)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let wanted = env["RO_SNAPSHOT_WINDOW"]
            guard let window = NSApp.windows.first(where: {
                      $0.isVisible && $0.contentView != nil && (wanted == nil || $0.title.contains(wanted!))
                  }),
                  // RO_SNAPSHOT_CONTENT: only the content, without the system title bar views.
                  let view = env["RO_SNAPSHOT_CONTENT"] != nil ? window.contentView : (window.contentView?.superview ?? window.contentView),
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            FileHandle.standardError.write(Data("snapshot: active=\(NSApp.isActive) key=\(window.isKeyWindow) responder=\(String(describing: window.firstResponder))\n".utf8))
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }
}
#endif
