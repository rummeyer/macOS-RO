// Makes the app icon sizes from docs/icon-source.png:
//   swift scripts/make-icon.swift docs/icon-source.png RO/Assets.xcassets/AppIcon.appiconset
//
// The source has a transparent background. The opaque body (alpha > 50 %)
// is scaled to Apple's 824 × 824 icon area on a 1024 grid and centred.
import AppKit

let args = CommandLine.arguments
let src = NSImage(contentsOfFile: args[1])!
var rect = NSRect(origin: .zero, size: src.size)
let cg = src.cgImage(forProposedRect: &rect, context: nil, hints: nil)!

// Bounding box of the opaque body.
let w = cg.width, h = cg.height
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] > 128 {
    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
} }
// Bitmap rows run top-down; CoreGraphics drawing is bottom-up.
let body = CGRect(x: minX, y: h - 1 - maxY, width: maxX - minX + 1, height: maxY - minY + 1)
print("body: \(body)")

func render(_ size: Int) -> Data {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    let unit = CGFloat(size) / 1024
    let scale = 824 * unit / max(body.width, body.height)
    let ox = CGFloat(size) / 2 - body.midX * scale
    let oy = CGFloat(size) / 2 - body.midY * scale
    c.draw(cg, in: CGRect(x: ox, y: oy, width: CGFloat(w) * scale, height: CGFloat(h) * scale))
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

for (name, px) in [("16", 16), ("16@2x", 32), ("32", 32), ("32@2x", 64), ("128", 128), ("128@2x", 256),
                   ("256", 256), ("256@2x", 512), ("512", 512), ("512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(args[2])/icon_\(name).png"))
}
