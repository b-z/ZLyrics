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
}
