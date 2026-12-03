// Draws the ZLyrics app icon: a note (with lyric lines beside it) on a dark rounded square,
// filled halfway in teal like a karaoke line being sung. Run: swift scripts/make-icon.swift
import SwiftUI
import AppKit

let out = URL(fileURLWithPath: "Resources/Assets.xcassets/AppIcon.appiconset")
let teal = Color(red: 0.56, green: 0.83, blue: 0.78)

struct Icon: View {
    let size: CGFloat
    var body: some View {
        // macOS icon grid: the body is 824/1024 of the canvas, continuous corners.
        let s = size * 0.805
        let note = Image(systemName: "music.note.list").font(.system(size: s * 0.52, weight: .bold))
        ZStack {
            RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.17, green: 0.19, blue: 0.25), Color(red: 0.06, green: 0.07, blue: 0.10)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.25), radius: size * 0.02, y: size * 0.01)
            ZStack {
                note.foregroundStyle(.white)
                note.foregroundStyle(teal).mask(alignment: .leading) { Rectangle().frame(width: s * 0.36) }
            }
            .frame(width: s, height: s)
        }
        .frame(width: s, height: s)
        .frame(width: size, height: size)
    }
}

MainActor.assumeIsolated {
    var images: [[String: String]] = []
    for pt in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let px = pt * scale
            let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
            let r = ImageRenderer(content: Icon(size: CGFloat(px)))
            r.scale = 1
            guard let cg = r.cgImage else { fatalError("render failed") }
            let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
            try! png.write(to: out.appendingPathComponent(name))
            images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
        }
    }
    let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    try! JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        .write(to: out.appendingPathComponent("Contents.json"))
    print("ok")
}
