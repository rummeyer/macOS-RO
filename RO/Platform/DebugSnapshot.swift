#if DEBUG
import AppKit

/// Debug builds only: `RO_SNAPSHOT=/path/to.png` writes a picture of the main
/// window after `RO_SNAPSHOT_DELAY` seconds (default 2), so the UI can be
/// checked without screen-recording permission.
enum DebugSnapshot {
    @MainActor
    static func scheduleIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["RO_SNAPSHOT"] else { return }
        let delay = Double(env["RO_SNAPSHOT_DELAY"] ?? "") ?? 2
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
