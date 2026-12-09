// Makes the app icon sizes from docs/icon-source.png:
//   swift scripts/make-icon.swift docs/icon-source.png RO/Assets.xcassets/AppIcon.appiconset
import AppKit
let args = CommandLine.arguments
let src = NSImage(contentsOfFile: args[1])!
var rect = NSRect(x: 0, y: 0, width: src.size.width, height: src.size.height)
let cg = src.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
// Square inside the drawn rounded rectangle (pixel coords, origin top-left).
let crop = cg.cropping(to: CGRect(x: 343, y: 95, width: 850, height: 850))!
func render(_ size: Int) -> Data {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(size) / 1024
    let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    ctx.interpolationQuality = .high
    ctx.addPath(CGPath(roundedRect: body, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil))
    ctx.clip()
    ctx.draw(crop, in: body)
    let out = ctx.makeImage()!
    return NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])!
}
for (name, px) in [("16", 16), ("16@2x", 32), ("32", 32), ("32@2x", 64), ("128", 128), ("128@2x", 256), ("256", 256), ("256@2x", 512), ("512", 512), ("512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(args[2])/icon_\(name).png"))
}
