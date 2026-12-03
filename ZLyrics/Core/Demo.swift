// ZLyrics · MPL-2.0

// Debug builds only: a made-up song for screenshots (README, website), so no real lyrics or
// album covers end up in them. `ZL_DIAG_DEMO=1` plays it instead of the real "now playing".
#if DEBUG

import AppKit
import LyricsService

enum Demo {
    /// `ZL_DIAG_DEMO=1` (or `en`): an English song; `ja`, `ko`, `zh`, `yue`: Japanese, Korean, Mandarin, Cantonese.
    static let variant = ProcessInfo.processInfo.environment["ZL_DIAG_DEMO"]
    static let enabled = variant != nil

    private struct Song { let title: String; let lines: [(String, String)] }

    /// Original words written for the demo, with a Chinese translation.
    private static let songs: [String: Song] = [
        "en": Song(title: "Porch Light", lines: [
            ("We left the porch light on for you", "我们为你留着门廊的灯"),
            ("The radio still hums our song", "收音机还在哼着我们的歌"),
            ("Hold on, the night is almost through", "再等等，夜晚就快过去"),
            ("Somewhere the morning sings along", "远处的清晨也在跟着唱"),
            ("Every road leads back to here", "每一条路都通回这里"),
            ("Every word I meant to say", "每一句我想说的话"),
            ("Is waiting on the window, clear", "都清清楚楚等在窗前"),
        ]),
        "ja": Song(title: "夜明けの窓", lines: [
            ("夜明けの窓に 小さな光", "黎明的窗边 有一束小小的光"),
            ("眠れない街を そっと照らした", "悄悄照亮了无眠的街道"),
            ("君の声が 遠くで響く", "你的声音 在远方回响"),
            ("忘れかけてた 歌を連れて", "带着那首快要忘记的歌"),
            ("何度でも 書き直せばいい", "无论多少次 重写就好"),
            ("明日の空は まだ白いまま", "明天的天空 依然一片空白"),
            ("ここから 始めよう", "就从这里 开始吧"),
        ]),
        "zh": Song(title: "路灯", lines: [
            ("窗外的风 吹过了整个夏天", ""),
            ("我把没说完的话 写在信里面", ""),
            ("路灯一盏一盏 亮到你的门前", ""),
            ("就算走得很慢 也会走到明天", ""),
            ("你听 有人在唱", ""),
            ("那首我们的歌", ""),
            ("一直唱到天亮", ""),
        ]),
        "yue": Song(title: "落雨天", lines: [
            ("落雨嘅街角 我等緊你", ""),
            ("唔使講太多 我都明白", ""),
            ("燈光照住我哋嘅影", ""),
            ("慢慢行 唔好急", ""),
            ("聽日嘅天氣 會好返", ""),
            ("你話過 會返嚟", ""),
            ("我喺度等", ""),
        ]),
        "ko": Song(title: "밤의 정원", lines: [
            ("창문 너머로 별이 내려와", "星星从窗外落下来"),
            ("작은 정원에 불을 밝혀", "点亮了小小的花园"),
            ("우리 같이 걸었던 길이", "我们一起走过的那条路"),
            ("아직도 따뜻하게 남아", "至今还温暖地留在那里"),
            ("천천히 걸어가도 괜찮아", "慢慢走也没关系"),
            ("내일도 여기서 만나", "明天也在这里见面吧"),
            ("밤이 지나가도", "就算夜晚过去"),
        ]),
    ]

    private static var song: Song { songs[variant ?? ""] ?? songs["en"]! }

    static var track: NowPlayingTrack {
        NowPlayingTrack(id: "zlyrics-demo", title: song.title, artist: "ZLyrics", album: "Demo",
                        duration: 214, bundleID: "com.apple.Music")
    }

    /// Where the demo stops: inside the third line.
    static let time: TimeInterval = 15.2

    static func lyrics() -> Lyrics? {
        var text = "[ti:\(track.title)]\n[ar:\(track.artist)]\n"
        for (k, line) in song.lines.enumerated() {
            let t = 2.0 + Double(k) * 6
            let stamp = String(format: "[%02d:%05.2f]", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
            text += "\(stamp)\(line.0)\n"
            if !line.1.isEmpty { text += "\(stamp)[tr:zh-Hans]\(line.1)\n" }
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
