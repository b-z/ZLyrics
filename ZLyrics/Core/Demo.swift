// ZLyrics · MPL-2.0

// Debug builds only: a made-up song for screenshots (README, website), so no real lyrics or
// album covers end up in them. `ZL_DIAG_DEMO=1` plays it instead of the real "now playing".
#if DEBUG

import AppKit
import LyricsService

enum Demo {
    static let enabled = ProcessInfo.processInfo.environment["ZL_DIAG_DEMO"] == "1"

    static let track = NowPlayingTrack(id: "zlyrics-demo", title: "夜明けの窓", artist: "ZLyrics", album: "Demo",
                                       duration: 214, bundleID: "com.apple.Music")

    /// Where the demo stops: inside the third line.
    static let time: TimeInterval = 15.2

    /// Original words written for the demo, with a Chinese translation.
    private static let lines: [(String, String)] = [
        ("夜明けの窓に 小さな光", "黎明的窗边 有一束小小的光"),
        ("眠れない街を そっと照らした", "悄悄照亮了无眠的街道"),
        ("君の声が 遠くで響く", "你的声音 在远方回响"),
        ("忘れかけてた 歌を連れて", "带着那首快要忘记的歌"),
        ("何度でも 書き直せばいい", "无论多少次 重写就好"),
        ("明日の空は まだ白いまま", "明天的天空 依然一片空白"),
        ("ここから 始めよう", "就从这里 开始吧"),
    ]

    static func lyrics() -> Lyrics? {
        var text = "[ti:\(track.title)]\n[ar:\(track.artist)]\n"
        for (k, line) in lines.enumerated() {
            let t = 2.0 + Double(k) * 6
            let stamp = String(format: "[%02d:%05.2f]", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
            text += "\(stamp)\(line.0)\n\(stamp)[tr:zh-Hans]\(line.1)\n"
        }
        return Lyrics(text)
    }

    /// A dawn sky over the sea, drawn here.
    static func artwork() -> NSImage {
        let size = NSSize(width: 600, height: 600)
        return NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 0.98, green: 0.72, blue: 0.52, alpha: 1),
                                NSColor(red: 0.80, green: 0.50, blue: 0.62, alpha: 1),
                                NSColor(red: 0.30, green: 0.27, blue: 0.50, alpha: 1)])!
                .draw(in: rect, angle: 90)
            NSColor(red: 1, green: 0.93, blue: 0.80, alpha: 0.95).setFill()
            NSBezierPath(ovalIn: NSRect(x: 220, y: 230, width: 160, height: 160)).fill()
            NSGradient(colors: [NSColor(red: 0.20, green: 0.22, blue: 0.40, alpha: 1),
                                NSColor(red: 0.42, green: 0.38, blue: 0.60, alpha: 1)])!
                .draw(in: NSRect(x: 0, y: 0, width: 600, height: 250), angle: 90)
            NSColor(white: 1, alpha: 0.35).setFill()
            for (k, w) in [180.0, 120, 70, 36].enumerated() {
                NSBezierPath(roundedRect: NSRect(x: 300 - w / 2, y: 215 - Double(k) * 34, width: w, height: 6), xRadius: 3, yRadius: 3).fill()
            }
            return true
        }
    }
}

#endif
