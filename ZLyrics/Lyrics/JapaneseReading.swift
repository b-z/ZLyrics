// ZLyrics · MPL-2.0

import Foundation
import LyricsService

/// Readings of Japanese lyrics, for the furigana above the kanji and the romaji line.
/// macOS's tokenizer gives each word a reading; this fixes the ones it gets wrong in songs (a
/// small dictionary: 昨日 きのう, 二つ ふたつ, 一人 ひとり …) and writes romaji itself (Hepburn):
/// っ doubles the next consonant (itta, not itsuta), the particles は へ を are read wa e o.
enum JapaneseReading {
    /// A piece of a line: what is written and how it is read (nil: nothing to read, e.g. "-").
    struct Token: Equatable {
        let surface: String
        let reading: String?
    }

    // MARK: Words the tokenizer reads wrongly (or that songs read their own way)

    static let corrections: [String: String] = [
        "昨日": "きのう", "今日": "きょう", "明日": "あした", "明後日": "あさって", "一昨日": "おととい",
        "今朝": "けさ", "今年": "ことし", "去年": "きょねん", "今夜": "こんや", "今宵": "こよい",
        "一人": "ひとり", "二人": "ふたり", "一つ": "ひとつ", "二つ": "ふたつ", "三つ": "みっつ", "四つ": "よっつ",
        "五つ": "いつつ", "一言": "ひとこと", "一緒": "いっしょ", "一瞬": "いっしゅん", "一番": "いちばん",
        "大人": "おとな", "子供": "こども", "上手": "じょうず", "下手": "へた", "部屋": "へや", "眼鏡": "めがね",
        "時計": "とけい", "七夕": "たなばた", "紅葉": "もみじ", "景色": "けしき", "笑顔": "えがお", "素顔": "すがお",
        "貴方": "あなた", "貴女": "あなた", "何処": "どこ", "何故": "なぜ", "何時": "いつ", "此処": "ここ",
        "其処": "そこ", "誰か": "だれか", "彼方": "かなた", "遥か": "はるか",
        "未来": "みらい", "永遠": "えいえん", "運命": "うんめい", "奇跡": "きせき", "宇宙": "うちゅう", "世界": "せかい",
        "日々": "ひび", "人々": "ひとびと", "時々": "ときどき", "色々": "いろいろ", "様々": "さまざま",
        "一日": "いちにち", "毎日": "まいにち", "最後": "さいご", "最初": "さいしょ", "真っ直ぐ": "まっすぐ",
        "真っ白": "まっしろ", "四角い": "しかくい", "日曜日": "にちようび", "月曜日": "げつようび", "火曜日": "かようび",
        "水曜日": "すいようび", "木曜日": "もくようび", "金曜日": "きんようび", "土曜日": "どようび", "曜日": "ようび", "真っ赤": "まっか", "真っ暗": "まっくら", "真っ青": "まっさお",
    ]
    private static let longestCorrection = corrections.keys.map(\.count).max() ?? 1

    /// Words corrected only when the tokenizer gives them as a word of their own: a single kanji
    /// can be part of a compound with another reading (空 そら, but 空気 くうき).
    static let wordCorrections: [String: String] = [
        "私": "わたし", "僕": "ぼく", "君": "きみ", "俺": "おれ", "心": "こころ", "涙": "なみだ", "夢": "ゆめ",
        "空": "そら", "風": "かぜ", "星": "ほし", "波": "なみ", "海": "うみ", "光": "ひかり", "花": "はな",
        "雨": "あめ", "雪": "ゆき", "月": "つき", "声": "こえ", "歌": "うた", "瞳": "ひとみ", "胸": "むね",
        "愛": "あい", "恋": "こい", "道": "みち", "朝": "あさ", "夜": "よる", "街": "まち", "春": "はる",
        "夏": "なつ", "秋": "あき", "冬": "ふゆ", "影": "かげ", "人": "ひと", "時": "とき",
        "瞬く": "またたく", "輝く": "かがやく", "想い": "おもい", "想う": "おもう", "願い": "ねがい",
    ]

    // MARK: Tokens

    static func tokens(_ text: String) -> [Token] {
        var out: [Token] = []
        let chars = Array(text)
        var run = ""
        var i = 0
        func flushRun() {
            if !run.isEmpty { out += tokenize(run); run = "" }
        }
        while i < chars.count {
            var matched = false
            for len in stride(from: min(longestCorrection, chars.count - i), through: 1, by: -1) {
                let word = String(chars[i..<i + len])
                if let reading = corrections[word] {
                    flushRun()
                    out.append(Token(surface: word, reading: reading))
                    i += len
                    matched = true
                    break
                }
            }
            if !matched { run.append(chars[i]); i += 1 }
        }
        flushRun()
        return out
    }

    /// The tokenizer's words, with gaps (spaces, symbols it skips) kept as tokens without reading.
    private static func tokenize(_ text: String) -> [Token] {
        let ns = text as NSString
        let cf = text as CFString
        let tokenizer = CFStringTokenizerCreate(nil, cf, CFRangeMake(0, CFStringGetLength(cf)), kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)
        var out: [Token] = []
        var cursor = 0
        while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
            let r = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            if r.location > cursor { out.append(Token(surface: ns.substring(with: NSRange(location: cursor, length: r.location - cursor)), reading: nil)) }
            let piece = ns.substring(with: NSRange(location: r.location, length: r.length))
            cursor = r.location + r.length
            guard isJapanese(piece) else { out.append(Token(surface: piece, reading: nil)); continue }
            if let fixed = wordCorrections[piece] {
                out.append(Token(surface: piece, reading: fixed))
            } else if !containsKanji(piece) {
                out.append(Token(surface: piece, reading: hiragana(piece)))
            } else if let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String,
                      let kana = latin.applyingTransform(.latinToHiragana, reverse: false) {
                out.append(Token(surface: piece, reading: kana))
            } else {
                out.append(Token(surface: piece, reading: nil))
            }
        }
        if cursor < ns.length { out.append(Token(surface: ns.substring(from: cursor), reading: nil)) }
        return out
    }

    // MARK: Furigana

    /// Furigana for a line: (character range, kana) for each word with kanji; the kana the word
    /// already spells out (okurigana: 見る → only み above 見) is left off.
    static func furigana(_ text: String) -> [(range: Range<Int>, kana: String)] {
        var out: [(Range<Int>, String)] = []
        var offset = 0
        for t in tokens(text) {
            let length = t.surface.count
            defer { offset += length }
            guard let reading = t.reading, containsKanji(t.surface) else { continue }
            var s = Array(hiragana(t.surface)), r = Array(reading)
            var head = 0
            while head < s.count - 1, head < r.count - 1, s[head] == r[head], !isKanji(s[head]) { head += 1 }
            var tail = 0
            while tail < s.count - head - 1, tail < r.count - head - 1, s[s.count - 1 - tail] == r[r.count - 1 - tail], !isKanji(s[s.count - 1 - tail]) { tail += 1 }
            s = Array(s[head..<(s.count - tail)]); r = Array(r[head..<(r.count - tail)])
            guard !s.isEmpty, !r.isEmpty, s != r else { continue }
            out.append((offset + head..<offset + head + s.count, String(r)))
        }
        return out
    }

    /// Writes our furigana into every line of `lyrics` (replacing any made before).
    static func annotate(_ lyrics: Lyrics) {
        for i in lyrics.lines.indices {
            let attrs = furigana(lyrics.lines[i].content).map {
                LyricsLine.Attachments.RangeAttribute.Attribute(range: $0.range, content: $0.kana)
            }
            lyrics.lines[i].attachments.furigana = LyricsLine.Attachments.RangeAttribute(attributes: attrs)
        }
    }

    // MARK: Romaji

    static func romaji(_ text: String) -> String {
        var words: [String] = []
        var glueNext = false       // the previous word ended in っ: no space, double the consonant
        for t in tokens(text) {
            guard let reading = t.reading else {
                let s = t.surface.trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { words.append(s) }
                glueNext = false
                continue
            }
            var word: String
            switch t.surface {
            case "は": word = "wa"
            case "へ": word = "e"
            case "を": word = "o"
            default: word = kanaToRomaji(reading)
            }
            let endsInSokuon = reading.hasSuffix("っ") || reading.hasSuffix("ッ")
            if word.hasSuffix("~") { word.removeLast() }
            if glueNext, let last = words.popLast() {
                word = last + doubled(word)
            } else if (reading.hasPrefix("っ") || t.surface == "た" || t.surface == "て"), let last = words.popLast() {
                // だ|って, 書い|た, 見|て: one word when read aloud.
                word = last + word
            }
            if !word.isEmpty { words.append(word) }
            // A lone っ glues the word before it to the next one.
            glueNext = endsInSokuon && !words.isEmpty
        }
        return words.joined(separator: " ")
            .replacingOccurrences(of: #"([\(（「『\[]) "#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #" ([\)）」』\],.!?、。！？])"#, with: "$1", options: .regularExpression)
    }

    /// っ before `word`: its first consonant doubled (ch → tch).
    private static func doubled(_ word: String) -> String {
        guard let first = word.first, !"aiueon".contains(first) else { return word }
        return word.hasPrefix("ch") ? "t" + word : String(first) + word
    }

    private static let table: [String: String] = {
        var t: [String: String] = [:]
        let rows: [(String, [String])] = [
            ("あいうえお", ["a", "i", "u", "e", "o"]), ("かきくけこ", ["ka", "ki", "ku", "ke", "ko"]),
            ("さしすせそ", ["sa", "shi", "su", "se", "so"]), ("たちつてと", ["ta", "chi", "tsu", "te", "to"]),
            ("なにぬねの", ["na", "ni", "nu", "ne", "no"]), ("はひふへほ", ["ha", "hi", "fu", "he", "ho"]),
            ("まみむめも", ["ma", "mi", "mu", "me", "mo"]), ("やゆよ", ["ya", "yu", "yo"]),
            ("らりるれろ", ["ra", "ri", "ru", "re", "ro"]), ("わゐゑを", ["wa", "i", "e", "o"]),
            ("がぎぐげご", ["ga", "gi", "gu", "ge", "go"]), ("ざじずぜぞ", ["za", "ji", "zu", "ze", "zo"]),
            ("だぢづでど", ["da", "ji", "zu", "de", "do"]), ("ばびぶべぼ", ["ba", "bi", "bu", "be", "bo"]),
            ("ぱぴぷぺぽ", ["pa", "pi", "pu", "pe", "po"]), ("ぁぃぅぇぉ", ["a", "i", "u", "e", "o"]),
            ("ゃゅょ", ["ya", "yu", "yo"]), ("ゔ", ["vu"]),
        ]
        for (kana, latin) in rows { for (k, l) in zip(kana, latin) { t[String(k)] = l } }
        t["ん"] = "n"
        // Combinations with small ゃゅょ and the foreign-sound ones.
        let yoon: [(String, String)] = [("き", "ky"), ("ぎ", "gy"), ("に", "ny"), ("ひ", "hy"), ("び", "by"), ("ぴ", "py"),
                                        ("み", "my"), ("り", "ry")]
        for (k, c) in yoon { t[k + "ゃ"] = c + "a"; t[k + "ゅ"] = c + "u"; t[k + "ょ"] = c + "o" }
        for (k, c) in [("し", "sh"), ("ち", "ch"), ("じ", "j"), ("ぢ", "j")] { t[k + "ゃ"] = c + "a"; t[k + "ゅ"] = c + "u"; t[k + "ょ"] = c + "o"; t[k + "ぇ"] = c + "e" }
        for (k, v) in [("ふぁ", "fa"), ("ふぃ", "fi"), ("ふぇ", "fe"), ("ふぉ", "fo"), ("てぃ", "ti"), ("でぃ", "di"),
                       ("とぅ", "tu"), ("どぅ", "du"), ("うぃ", "wi"), ("うぇ", "we"), ("うぉ", "wo"), ("ゔぁ", "va"),
                       ("ゔぃ", "vi"), ("ゔぇ", "ve"), ("ゔぉ", "vo"), ("つぁ", "tsa"), ("いぇ", "ye")] { t[k] = v }
        return t
    }()

    static func kanaToRomaji(_ kana: String) -> String {
        let s = Array(hiragana(kana))
        var out = ""
        var i = 0
        var sokuon = false
        var afterN = false
        while i < s.count {
            let c = s[i]
            if c == "っ" { sokuon = true; i += 1; continue }
            if c == "ー" {
                if let v = out.last(where: { "aiueo".contains($0) }) { out.append(v) }
                i += 1; continue
            }
            var piece: String?
            if i + 1 < s.count, let two = table[String(s[i...i + 1])] { piece = two; i += 2 }
            else if let one = table[String(c)] { piece = one; i += 1 }
            else { out.append(c); i += 1; sokuon = false; continue }
            var p = piece!
            if sokuon { p = doubled(p); sokuon = false }
            // ん before a vowel or y: n' keeps the syllables apart (kin'en).
            if afterN, let f = p.first, "aiueoy".contains(f) { out.append("'") }
            afterN = p == "n"
            out += p
        }
        // A trailing っ (a cut-off word, "あっ"): mark it so the next word can take it.
        if sokuon { out.append("~") }
        return out
    }

    // MARK: Characters

    static func hiragana(_ s: String) -> String {
        String(s.unicodeScalars.map { v -> Character in
            (0x30A1...0x30F6).contains(v.value) ? Character(UnicodeScalar(v.value - 0x60)!) : Character(v)
        })
    }

    static func isKanji(_ c: Character) -> Bool {
        c.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) || $0.value == 0x3005 }
    }

    static func containsKanji(_ s: String) -> Bool { s.contains(where: isKanji) }

    static func isJapanese(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) } || containsKanji(s)
    }
}
