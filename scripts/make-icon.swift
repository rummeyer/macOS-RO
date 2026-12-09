// Makes the app icon sizes from docs/icon-source.png:
//   swift scripts/make-icon.swift docs/icon-source.png RO/Assets.xcassets/AppIcon.appiconset
//
// macOS 26 masks app icons itself and shrinks icons that bring their own
// shape into a grey frame. So the icon is full-bleed: the inside of the
// source's rounded square (opaque body, minus its bevelled edge) is cropped
// and scaled to the whole canvas; the corners the crop leaves transparent are
// filled with the background grey. The system applies the rounded mask.
import AppKit

let args = CommandLine.arguments
let src = NSImage(contentsOfFile: args[1])!
var rect = NSRect(origin: .zero, size: src.size)
let cg = src.cgImage(forProposedRect: &rect, context: nil, hints: nil)!

// Bounding box of the fully opaque body.
let w = cg.width, h = cg.height
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] > 250 {
    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
} }

// Square crop centred on the body, inset past the bevelled edge.
let side = Double(min(maxX - minX, maxY - minY))
let half = side / 2 - side * 0.03
let centre = (x: Double(minX + maxX) / 2, y: Double(minY + maxY) / 2)
let crop = cg.cropping(to: CGRect(x: centre.x - half, y: centre.y - half, width: 2 * half, height: 2 * half))!
let background = CGColor(srgbRed: 0.47, green: 0.49, blue: 0.53, alpha: 1)

func render(_ size: Int) -> Data {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    let all = CGRect(x: 0, y: 0, width: size, height: size)
    c.setFillColor(background)
    c.fill(all)
    c.draw(crop, in: all)
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

for (name, px) in [("16", 16), ("16@2x", 32), ("32", 32), ("32@2x", 64), ("128", 128), ("128@2x", 256),
                   ("256", 256), ("256@2x", 512), ("512", 512), ("512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(args[2])/icon_\(name).png"))
}
