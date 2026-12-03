// ZLyrics · MPL-2.0

// Debug builds only: a made-up song for screenshots (README, website), so no real lyrics or
// album covers end up in them. `ZL_DIAG_DEMO=1` plays it instead of the real "now playing".
#if DEBUG

import AppKit
import LyricsService

enum Demo {
    /// `ZL_DIAG_DEMO=1` (or `fr`): a French song; `ja`, `ko`, `zh`, `yue`: Japanese, Korean, Mandarin, Cantonese.
    static let variant = ProcessInfo.processInfo.environment["ZL_DIAG_DEMO"]
    static let enabled = variant != nil

    private struct Song {
        let title: String; var hue: CGFloat = 0.72; let lines: [(String, String)]
        /// English and Japanese translations, for the English and Japanese screenshots.
        var en: [String] = []; var ja: [String] = []
    }

    /// Original words written for the demo, with translations.
    private static let songs: [String: Song] = [
        "fr": Song(title: "Sous la même lune", hue: 0.06, lines: [
            ("Les fenêtres s'allument une à une", "窗户一扇接一扇亮起来"),
            ("La ville respire encore un peu", "城市还在轻轻呼吸"),
            ("On danse sous la même lune", "我们在同一轮月亮下跳舞"),
            ("Sans rien se dire, juste nous deux", "什么也不说，只有我们两个"),
            ("Demain viendra bien assez tôt", "明天很快就会来"),
            ("Garde ta main contre la mienne", "把你的手贴着我的手"),
            ("Encore un mot, encore un écho", "再说一句，再响一声"),
        ], en: ["The windows light up one by one", "The city is still softly breathing", "We dance beneath the same moon", "Saying nothing, just the two of us", "Tomorrow will come soon enough", "Keep your hand against mine", "One more word, one more echo"],
            ja: ["窓がひとつ またひとつ灯っていく", "街はまだ 静かに息をしている", "同じ月の下で 踊るふたり", "何も言わずに ふたりきりで", "明日はすぐに やって来る", "その手を 私の手に重ねて", "もう一言 もう一度こだまを"]),
        "ja": Song(title: "夜明けの窓", hue: 0.93, lines: [
            ("夜明けの窓に 小さな光", "黎明的窗边 有一束小小的光"),
            ("眠れない街を そっと照らした", "悄悄照亮了无眠的街道"),
            ("君の声が 遠くで響く", "你的声音 在远方回响"),
            ("忘れかけてた 歌を連れて", "带着那首快要忘记的歌"),
            ("何度でも 書き直せばいい", "无论多少次 重写就好"),
            ("明日の空は まだ白いまま", "明天的天空 依然一片空白"),
            ("ここから 始めよう", "就从这里 开始吧"),
        ], en: ["A small light at the window at dawn", "Gently lit up the sleepless streets", "Your voice echoes far away", "Bringing back a song I'd almost forgotten", "We can rewrite it as many times as it takes", "Tomorrow's sky is still blank", "Let's start from here"]),
        "zh": Song(title: "路灯", hue: 0.11, lines: [
            ("窗外的风 吹过了整个夏天", ""),
            ("我把没说完的话 写在信里面", ""),
            ("路灯一盏一盏 亮到你的门前", ""),
            ("就算走得很慢 也会走到明天", ""),
            ("你听 有人在唱", ""),
            ("那首我们的歌", ""),
            ("一直唱到天亮", ""),
        ], en: ["The wind outside blew through the whole summer", "I wrote what I never finished saying in a letter", "Streetlights come on one by one, all the way to your door", "Even if I walk slowly, I'll make it to tomorrow", "Listen, someone is singing", "That song of ours", "Singing until the sun comes up"],
            ja: ["窓の外の風が 夏じゅう吹き抜けた", "言いそびれた言葉を 手紙に書いた", "街灯がひとつずつ 君の家の前まで灯る", "ゆっくり歩いても 明日にはたどり着く", "ほら 誰かが歌ってる", "ぼくらのあの歌を", "夜が明けるまで"]),
        "yue": Song(title: "落雨天", hue: 0.58, lines: [
            ("落雨嘅街角 我等緊你", ""),
            ("唔使講太多 我都明白", ""),
            ("燈光照住我哋嘅影", ""),
            ("慢慢行 唔好急", ""),
            ("聽日嘅天氣 會好返", ""),
            ("你話過 會返嚟", ""),
            ("我喺度等", ""),
        ], en: ["On a rainy street corner, I'm waiting for you", "No need to say much, I understand", "The lights fall on our shadows", "Walk slowly, don't hurry", "Tomorrow the weather will clear up", "You said you'd come back", "I'm waiting here"],
            ja: ["雨の街角で 君を待っている", "多くは言わなくても わかってる", "灯りが ふたりの影を照らす", "ゆっくり歩こう 急がずに", "明日はきっと 晴れるだろう", "帰ってくると 君は言った", "ここで待っている"]),
        "ko": Song(title: "밤의 정원", hue: 0.47, lines: [
            ("창문 너머로 별이 내려와", "星星从窗外落下来"),
            ("작은 정원에 불을 밝혀", "点亮了小小的花园"),
            ("우리 같이 걸었던 길이", "我们一起走过的那条路"),
            ("아직도 따뜻하게 남아", "至今还温暖地留在那里"),
            ("천천히 걸어가도 괜찮아", "慢慢走也没关系"),
            ("내일도 여기서 만나", "明天也在这里见面吧"),
            ("밤이 지나가도", "就算夜晚过去"),
        ], en: ["Stars come down past the window", "Lighting up the little garden", "The road we walked together", "Is still warm where we left it", "It's okay to walk slowly", "Let's meet here again tomorrow", "Even when the night is over"],
            ja: ["窓の向こうから 星が降りてくる", "小さな庭に 明かりを灯して", "ふたりで歩いた あの道が", "今もあたたかく 残っている", "ゆっくり歩いても 大丈夫", "明日もここで 会おう", "夜が過ぎても"]),
    ]

    private static var song: Song { songs[variant ?? ""] ?? songs["fr"]! }

    static var track: NowPlayingTrack {
        NowPlayingTrack(id: "zlyrics-demo", title: song.title, artist: "ZLyrics", album: "Demo",
                        duration: 214, bundleID: "com.apple.Music")
    }

    /// Where the demo stops: inside the third line, or line `ZL_DIAG_DEMO_LINE` (counted from 0).
    static let time: TimeInterval = {
        guard let n = ProcessInfo.processInfo.environment["ZL_DIAG_DEMO_LINE"].flatMap(Int.init) else { return 15.2 }
        return 2 + Double(n) * 6 + 1.2
    }()

    static func lyrics() -> Lyrics? {
        var text = "[ti:\(track.title)]\n[ar:\(track.artist)]\n"
        for (k, line) in song.lines.enumerated() {
            let t = 2.0 + Double(k) * 6
            let stamp = String(format: "[%02d:%05.2f]", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
            text += "\(stamp)\(line.0)\n"
            if !line.1.isEmpty { text += "\(stamp)[tr:zh-Hans]\(line.1)\n" }
            if k < song.en.count { text += "\(stamp)[tr:en]\(song.en[k])\n" }
            if k < song.ja.count { text += "\(stamp)[tr:ja]\(song.ja[k])\n" }
        }
        return Lyrics(text)
    }

    /// A sky over the sea, drawn here, in the song's own colour (the lyrics' highlight follows it).
    static func artwork() -> NSImage {
        let h = song.hue
        func c(_ dh: CGFloat, _ s: CGFloat, _ b: CGFloat) -> NSColor {
            NSColor(hue: (h + dh + 1).truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: 1)
        }
        return NSImage(size: NSSize(width: 600, height: 600), flipped: false) { rect in
            NSGradient(colors: [c(0.04, 0.35, 0.98), c(0, 0.55, 0.85), c(-0.04, 0.6, 0.55)])!.draw(in: rect, angle: 90)
            NSColor(hue: h, saturation: 0.12, brightness: 1, alpha: 0.95).setFill()
            NSBezierPath(ovalIn: NSRect(x: 220, y: 230, width: 160, height: 160)).fill()
            NSGradient(colors: [c(-0.03, 0.6, 0.3), c(-0.02, 0.5, 0.55)])!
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
