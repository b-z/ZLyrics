// ZLyrics · MPL-2.0

import XCTest
import AppKit
import LyricsService
@testable import ZLyrics

final class LyricsTests: XCTestCase {
    private func lyrics(_ lines: [String]) -> Lyrics {
        Lyrics(lines: lines.enumerated().map { LyricsLine(content: $1, position: Double($0) * 5) }, idTags: [:])
    }

    func testHeadingWithSongAndSingerIsDropped() {
        let l = lyrics(["JEWEL - 濱崎步 (浜崎あゆみ)", "灰色の四角い空の下を今日も", "JEWEL"])
        LyricsLanguage.dropTitleLines(l, title: "JEWEL", artist: "浜崎あゆみ")
        XCTAssertEqual(l.lines.map(\.content), ["灰色の四角い空の下を今日も", "JEWEL"])
    }

    func testSungLineWithTheTitleStays() {
        let l = lyrics(["Lemon", "夢ならばどれほどよかったでしょう"])
        LyricsLanguage.dropTitleLines(l, title: "Lemon", artist: "米津玄師")
        XCTAssertEqual(l.lines.count, 2)
    }

    func testSameCoverMatchesAndOtherCoverDoesNot() {
        func image(_ colors: [NSColor]) -> NSImage {
            NSImage(size: NSSize(width: 60, height: 60), flipped: false) { r in
                for (i, c) in colors.enumerated() {
                    c.setFill()
                    NSRect(x: 0, y: r.height / CGFloat(colors.count) * CGFloat(i), width: r.width, height: r.height / CGFloat(colors.count)).fill()
                }
                return true
            }
        }
        let a = image([.red, .blue, .yellow]), b = image([.red, .blue, .yellow]), c = image([.green, .black, .white])
        XCTAssertLessThan(ArtworkMatch.difference(a, b)!, 5)
        XCTAssertGreaterThan(ArtworkMatch.difference(a, c)!, ArtworkMatch.threshold)
    }

    func testOffsetFormatting() {
        XCTAssertEqual(formatOffset(0.25), "+0.2s")
        XCTAssertEqual(formatOffset(-1.5), "−1.5s")
        XCTAssertEqual(formatTime(215), "3:35")
    }

    func testCoverTitleWithSlashAndPerformanceNote() {
        let info = searchInfo(title: "back number / 風の強い日 【女性、ピアノ】", artist: "Uru")
        let readings = [(info.title, info.artist)] + (info.alternative.map { [($0.title, $0.artist)] } ?? [])
        XCTAssertTrue(readings.contains { $0.0 == "風の強い日" && $0.1 == "back number" }, "\(readings)")
        XCTAssertFalse(readings.contains { $0.0.contains("ピアノ") })
    }

    func testSlashWithUploaderOnOneSide() {
        let info = searchInfo(title: "Lemon / 米津玄師", artist: "米津玄師")
        XCTAssertEqual(info.title, "Lemon")
        XCTAssertNil(info.alternative)
    }

    func testSongInCornerBracketsStillFound() {
        XCTAssertEqual(searchInfo(title: "Uru『あなたがいることで』MV", artist: "Uru").title, "あなたがいることで")
    }

    func testHanGlyphLocaleFollowsScript() {
        let simplified = lyrics(["我们说过的话", "风吹过这座城市"])
        let traditional = lyrics(["我們說過的話", "風吹過這座城市"])
        func id(_ l: Lyrics, _ cantonese: Bool = false) -> String? {
            LyricsLanguage.textLocale(language: LyricsLanguage.detect(l), lyrics: l, cantonese: cantonese)?.identifier
        }
        XCTAssertEqual(id(simplified), "zh-Hans")
        XCTAssertEqual(id(traditional), "zh-Hant")
        XCTAssertEqual(id(traditional, true), "zh-HK")
        XCTAssertEqual(id(lyrics(["夢ならばどれほどよかったでしょう"])), "ja")
        XCTAssertNil(id(lyrics(["Je ne regrette rien"])))
    }
}
