// ZLyrics · MPL-2.0

import XCTest
@testable import ZLyrics

/// Romanisation and furigana: the rules that are easy to break without noticing.
final class ReadingTests: XCTestCase {
    func testKoreanFollowsPronunciation() {
        let cases = [
            "십육": "simnyuk", "같이": "gachi", "신라": "silla", "설날": "seollal", "좋다": "jota",
            "국물": "gungmul", "감사합니다": "gamsahamnida", "괜찮아": "gwaenchana", "없어": "eopseo",
            "굳이": "guji", "밝히다": "balkida", "열여섯": "yeollyeoseot",
        ]
        for (word, expected) in cases {
            XCTAssertEqual(Hangul.romanize(word), expected, word)
        }
        XCTAssertEqual(Hangul.romanize("널 사랑해요!"), "neol saranghaeyo!")
    }

    func testJapaneseRomaji() {
        let cases = [
            "君は僕へ手紙を書いた": "kimi wa boku e tegami o kaita",
            "言ってしまった": "itte shimatta",
            "だって": "datte",
            "ちょっと待って": "chotto matte",
            "昨日 今日 明日": "kinou kyou ashita",
            "そうきっとほら二つの未来が": "sou kitto hora futatsu no mirai ga",
            "結局": "kekkyoku",
            "恋愛": "ren'ai",
            "ミスター": "misutaa",
            "JEWEL - 浜崎あゆみ (浜崎あゆみ)": "JEWEL - hamazaki ayumi (hamazaki ayumi)",
        ]
        for (line, expected) in cases {
            XCTAssertEqual(JapaneseReading.romaji(line), expected, line)
        }
    }

    func testFuriganaSkipsOkuriganaAndUsesCorrections() {
        let f = JapaneseReading.furigana("昨日見た")
        XCTAssertEqual(f.first?.kana, "きのう")
        XCTAssertEqual(f.first?.range, 0..<2)
        XCTAssertTrue(f.contains { $0.kana == "み" && $0.range == 2..<3 })
    }

    func testSingleKanjiCorrectionsDoNotBreakCompounds() {
        XCTAssertTrue(JapaneseReading.furigana("波").contains { $0.kana == "なみ" })
        XCTAssertFalse(JapaneseReading.furigana("空気").contains { $0.kana == "そら" })
    }

    func testPinyinReadsCommonPolyphonesByWord() {
        func py(_ s: String) -> String { Pinyin.syllables(s).joined(separator: " ") }
        XCTAssertEqual(py("银行"), "yín háng")
        XCTAssertEqual(py("音乐让我快乐"), "yīn yuè ràng wǒ kuài lè")
        XCTAssertEqual(py("重新长大"), "chóng xīn zhǎng dà")
        XCTAssertEqual(py("慢慢地走"), "màn màn de zǒu")
        XCTAssertEqual(py("大地"), "dà dì")
        XCTAssertEqual(py("我记得"), "wǒ jì de")
        XCTAssertEqual(py("銀行"), "yín háng")
        let seg = Pinyin.segments("你好 world")
        XCTAssertEqual(seg.map(\.text), ["你", "好", " world"])
        XCTAssertEqual(seg.map(\.ruby), ["nǐ", "hǎo", nil])
    }

    func testTranslationTargetMatchesSongLanguage() {
        let d = UserDefaults.standard
        let old = d.string(forKey: PrefKey.translationTarget)
        defer { d.set(old, forKey: PrefKey.translationTarget) }
        d.set("ja", forKey: PrefKey.translationTarget)
        XCTAssertTrue(TranslationTarget.matches(songLanguage: "ja"))
        XCTAssertFalse(TranslationTarget.matches(songLanguage: "zh"))
        XCTAssertEqual(TranslationTarget.tagCodes(), ["ja"])
        d.set("zh-Hant", forKey: PrefKey.translationTarget)
        XCTAssertTrue(TranslationTarget.matches(songLanguage: "zh"))
        XCTAssertEqual(TranslationTarget.tagCodes("zh-Hans").last!, nil)
        XCTAssertTrue(AITranslator.systemPrompt(for: "fr").contains("French (Français)"))
    }

    /// A custom AI prompt belongs to one target language; the others keep their built-in prompt.
    func testCustomPromptIsPerTarget() {
        let d = UserDefaults.standard
        let keys = [PrefKey.translationTarget, PrefKey.aiPrompt(for: "fr"), PrefKey.aiPrompt(for: "ja")]
        let old = keys.map { d.string(forKey: $0) }
        defer { for (k, v) in zip(keys, old) { d.set(v, forKey: k) } }
        XCTAssertEqual(PrefKey.aiPrompt(for: "zh-Hans"), PrefKey.aiPrompt)
        d.set("Mon prompt", forKey: PrefKey.aiPrompt(for: "fr"))
        d.removeObject(forKey: PrefKey.aiPrompt(for: "ja"))
        d.set("fr", forKey: PrefKey.translationTarget)
        XCTAssertEqual(Prefs.aiPrompt, "Mon prompt")
        d.set("ja", forKey: PrefKey.translationTarget)
        XCTAssertTrue(Prefs.aiPrompt.contains("Japanese"))
        XCTAssertFalse(TranslationTarget.promptName("fr").isEmpty)
    }

    func testUpdateVersionCompareAndRelease() throws {
        XCTAssertTrue(Updater.isNewer("1.0.10", than: "1.0.9"))
        XCTAssertTrue(Updater.isNewer("1.1", than: "1.0.9"))
        XCTAssertFalse(Updater.isNewer("1.0.8", than: "1.0.8"))
        XCTAssertFalse(Updater.isNewer("1.0.7", than: "1.0.8"))
        let json = """
        {"tag_name": "v1.0.9", "body": "- 新功能", "html_url": "https://github.com/b-z/ZLyrics/releases/tag/v1.0.9",
         "assets": [{"name": "ZLyrics.zip", "browser_download_url": "https://github.com/b-z/ZLyrics/releases/download/v1.0.9/ZLyrics.zip"}]}
        """
        let r = try Updater.parse(Data(json.utf8))
        XCTAssertEqual(r.version, "1.0.9")
        XCTAssertEqual(r.zip.lastPathComponent, "ZLyrics.zip")
    }

    func testSongAboutPromptAndSources() {
        let web = SongAboutModel.systemPrompt(language: "Japanese", web: true)
        XCTAssertTrue(web.hasPrefix("First search the web"))
        XCTAssertTrue(web.contains("in Japanese"))
        XCTAssertFalse(SongAboutModel.systemPrompt(language: "English", web: false).contains("search the web"))
        let user = SongAboutModel.userMessage(title: "Lemon", artist: "米津玄師", album: "", duration: 255,
                                              lyrics: ["夢ならばどれほどよかったでしょう", "夢ならばどれほどよかったでしょう", ""], language: "Japanese")
        XCTAssertEqual(user, "Title: Lemon\nArtist: 米津玄師\nLength: 4:15\n\nLyrics:\n夢ならばどれほどよかったでしょう\n\nAnswer in Japanese, 3 to 5 sentences.")
        XCTAssertEqual(SongAboutModel.clean("**Lemon** は…\n"), "Lemon は…")
        let s = { (u: String) in AITranslator.Source(title: u, url: URL(string: u)!) }
        XCTAssertEqual(SongAboutModel.distinct([s("https://a.com/1"), s("https://a.com/2"), s("https://b.com/")]).map(\.title),
                       ["https://a.com/1", "https://b.com/"])
    }
}
