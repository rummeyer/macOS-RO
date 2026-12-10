import AppKit

/// Small Workbench-style images for the retro theme, drawn from pixel maps
/// in the theme's pens (one Amiga pixel = one point), after RO's originals:
/// the drawer in a directory's size column and the drive on the Volumes page.
enum RetroIcons {
    /// `w` shine, `k` shadow, `b` fill (blue), `l` light grey, `.` transparent.
    static let drawerMap = [
        "..kbbbbbbbbbbk..",
        "wwwwwwwwwwwwwww.",
        "wllllllllllllllk",
        "wllllllwwllllllk",
        "wllllllkbllllllk",
        "wllllllllllllllk",
        ".kkkkkkkkkkkkkkk",
    ]

    static let volumeMap = [
        "wwwwwwwwwwwwwwwb",
        "wkkkwwwwwwwwwwwk",
        "wwwwwbwbwbwbwwwb",
        "wwwwwwwwwwwwwwwk",
        "bkkkkkkkkkkkkkkk",
    ]

    @MainActor static func drawer(_ theme: Theme) -> NSImage { image(drawerMap, theme) }
    @MainActor static func volume(_ theme: Theme) -> NSImage { image(volumeMap, theme) }

    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor
    static func image(_ map: [String], _ theme: Theme) -> NSImage {
        let key = theme.id + map.joined()
        if let cached = cache[key] { return cached }
        let pens: [Character: NSColor] = [
            "w": theme.shinePen, "k": theme.shadowPen, "b": theme.fillPen, "l": theme.lightPen,
        ]
        let width = map.map(\.count).max() ?? 0
        let image = NSImage(size: NSSize(width: width, height: map.count), flipped: true) { _ in
            for (y, row) in map.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let pen = pens[ch] else { continue }
                    pen.setFill()
                    NSRect(x: x, y: y, width: 1, height: 1).fill()
                }
            }
            return true
        }
        image.accessibilityDescription = map == drawerMap ? "Directory" : "Volume"
        cache[key] = image
        return image
    }
}
