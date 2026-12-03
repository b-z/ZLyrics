// Draws the ZLyrics app icon: two lyric lines floating on a dark rounded square,
// the first half-sung in the accent colour. Run: swift scripts/make-icon.swift
import AppKit

let out = URL(fileURLWithPath: "Resources/Assets.xcassets/AppIcon.appiconset")
let accent = NSColor(srgbRed: 0.949, green: 0.714, blue: 0.427, alpha: 1)

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // macOS icon grid: 824/1024 body, 185 corner radius.
    let inset = s * 100 / 1024
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let path = NSBezierPath(roundedRect: body, xRadius: s * 185 / 1024, yRadius: s * 185 / 1024)
    NSGradient(colors: [NSColor(srgbRed: 0.16, green: 0.18, blue: 0.24, alpha: 1),
                        NSColor(srgbRed: 0.07, green: 0.08, blue: 0.11, alpha: 1)])!.draw(in: path, angle: -90)
    // Main line: sung part in accent, rest white.
    let h = s * 0.085, y1 = s * 0.50, x0 = s * 0.24, x1 = s * 0.76
    let split = s * 0.53
    func bar(_ x: CGFloat, _ w: CGFloat, _ y: CGFloat, _ height: CGFloat, _ c: NSColor) {
        c.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: height), xRadius: height / 2, yRadius: height / 2).fill()
    }
    bar(x0, split - x0, y1, h, accent)
    bar(split + s * 0.02, x1 - split - s * 0.02, y1, h, .white)
    // Translation line, smaller and dimmer, centred below.
    bar(s * 0.33, s * 0.34, y1 - s * 0.13, h * 0.55, NSColor.white.withAlphaComponent(0.55))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try! draw(pt * scale).write(to: out.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
    }
}
let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    .write(to: out.appendingPathComponent("Contents.json"))
print("ok")
