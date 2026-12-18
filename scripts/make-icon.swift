// Builds the macOS app icon set and docs/icon.png from the logo artwork.
// Usage: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("docs/FilterWall_logo.jpeg")
let iconSet = root.appendingPathComponent("FilterWall/Resources/Assets.xcassets/AppIcon.appiconset")

guard let image = NSImage(contentsOf: source), let artwork = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("Cannot read \(source.path)")
}

// The rounded tile inside the artwork, as a fraction of its width.
let tile = CGRect(x: 0.101, y: 0.101, width: 0.798, height: 0.798)
let side = CGFloat(artwork.width)
let cropRect = CGRect(x: tile.minX * side, y: tile.minY * side, width: tile.width * side, height: tile.height * side)
guard let cropped = artwork.cropping(to: cropRect) else { fatalError("Cannot crop the artwork") }

func render(_ pixels: Int) -> Data {
    let size = CGFloat(pixels)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    // macOS icons sit on a rounded square that leaves a margin around the canvas.
    let inset = size * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = body.width * 0.2237
    context.setShadow(offset: CGSize(width: 0, height: -size * 0.012), blur: size * 0.03,
                      color: CGColor(gray: 0, alpha: 0.35))
    context.addPath(CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.setFillColor(CGColor(srgbRed: 0.05, green: 0.07, blue: 0.11, alpha: 1))
    context.fillPath()
    context.setShadow(offset: .zero, blur: 0, color: nil)
    context.addPath(CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.clip()
    // Slightly oversized so the artwork's own border falls outside the mask.
    context.draw(cropped, in: body.insetBy(dx: -body.width * 0.012, dy: -body.width * 0.012))
    let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
    return bitmap.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(points * scale).write(to: iconSet.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: iconSet.appendingPathComponent("Contents.json"))
try render(1024).write(to: root.appendingPathComponent("docs/icon.png"))
print("Wrote \(images.count) icons and docs/icon.png")
