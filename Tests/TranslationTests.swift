// ZLyrics · MPL-2.0

import XCTest
@testable import ZLyrics
import LyricsService

final class TranslationTests: XCTestCase {
    func testRepeatedLinesTakeTheirOwnTranslationInOrder() {
        let v = TranslationVersion(source: "t", pairs: [
            .init(original: "Hello", translation: "你好1"),
            .init(original: "World", translation: "世界"),
            .init(original: "hello ", translation: "你好2"),
        ])
        XCTAssertEqual(v.match(["Hello", "World", "Hello", "Hello", "Other"]), [0, 1, 2, 2, nil])
    }

    func testParsesNumberedAnswerInAnyCommonStyle() throws {
        let answer = """
        ```
        1. 第一句
        **2.** 第二句
        3、第三句
        4：第四句
        5．第五句
        ```
        """
        let lines = try ManualTranslation.parse(answer, lineCount: 5).get()
        XCTAssertEqual(lines, [0: "第一句", 1: "第二句", 2: "第三句", 3: "第四句", 4: "第五句"])
    }

    func testUnnumberedAnswerIsTakenInOrderOnlyWhenCountsMatch() throws {
        XCTAssertEqual(try ManualTranslation.parse("甲\n乙", lineCount: 2).get(), [0: "甲", 1: "乙"])
        guard case .failure(.unreadable) = ManualTranslation.parse("甲\n乙\n丙", lineCount: 2) else {
            return XCTFail("three rows for two lines must not be guessed")
        }
    }

    func testTooFewLinesIsRefused() {
        guard case .failure(.tooFew(1, of: 4)) = ManualTranslation.parse("1. 只有一句", lineCount: 4) else {
            return XCTFail("one line out of four should be refused")
        }
    }
}

final class TranslationShiftTests: XCTestCase {
    func testShiftDownLeavesAGapAndUpClosesIt() {
        let t = ["a", "bc", "d", "e"]
        XCTAssertEqual(TranslationShift.shift(t, from: 1, by: 1), ["a", "", "bc", "d"])
        XCTAssertEqual(TranslationShift.shift(t, from: 1, by: -1), ["a", "d", "e", ""])
    }
}

final class CandidateScoreTests: XCTestCase {
    func testExactMatchScoresHighAndOtherSongLow() {
        let good = CandidateScore(title: "Lemon", artist: "米津玄師", length: 255, wantTitle: "Lemon", wantArtist: "米津玄師",
                                  wantLength: 254.5, wordTiming: true, translation: false)
        XCTAssertEqual(good.total, 95)
        let other = CandidateScore(title: "Flamingo", artist: "米津玄師", length: 230, wantTitle: "Lemon", wantArtist: "米津玄師",
                                   wantLength: 254.5, wordTiming: false, translation: false)
        XCTAssertLessThan(other.total, 40)
    }

    func testUnrelatedWhenNeitherTitleNorSingerFits() {
        let moonride = CandidateScore(title: "Moonride", artist: "Hearts2Hearts", length: 176, wantTitle: "Breaking Up", wantArtist: "Ujoo",
                                      wantLength: 234, wordTiming: false, translation: false)
        XCTAssertTrue(moonride.unrelated)
        let cover = CandidateScore(title: "Breaking Up", artist: "Someone", length: 234, wantTitle: "Breaking Up", wantArtist: "Ujoo",
                                   wantLength: 234, wordTiming: false, translation: false)
        XCTAssertFalse(cover.unrelated)
    }

    func testInterleavedRomanizationIsDetectedAndPenalised() {
        let ja = ["夢を見ていた", "Yume wo mite ita", "君の声が", "Kimi no koe ga", "遠くで響く", "Tooku de hibiku", "まだ", "Mada"]
        let interleaved = ja.enumerated().map { (time: TimeInterval($0.offset / 2) * 4, text: $0.element) }
        XCTAssertTrue(Lyrics.interleavesRomanization(interleaved))
        // A song that merely has English lines between Japanese ones, at their own times.
        let mixed = ja.enumerated().map { (time: TimeInterval($0.offset) * 4, text: $0.element) }
        XCTAssertFalse(Lyrics.interleavesRomanization(mixed))
        let plain = ["夢を見ていた", "君の声が", "遠くで響く"].enumerated().map { (time: TimeInterval($0.offset) * 4, text: $0.element) }
        XCTAssertFalse(Lyrics.interleavesRomanization(plain))
        let score = CandidateScore(title: "Lemon", artist: "米津玄師", length: 255, wantTitle: "Lemon", wantArtist: "米津玄師",
                                   wantLength: 254.5, wordTiming: false, translation: false, interleavedRomanization: true)
        XCTAssertEqual(score.total, 60)
    }
}

final class TranslationMergeTests: XCTestCase {
    private func version(_ text: String, _ source: String, _ day: Double) -> TranslationVersion {
        TranslationVersion(source: source, date: Date(timeIntervalSince1970: day * 86400), pairs: [.init(original: "a", translation: text)])
    }

    func testMergeKeepsEveryVersionOnceAndLocalCurrentWins() {
        let shared = version("一", "A", 1)
        let mine = version("二", "B", 2), theirs = version("三", "C", 3)
        var copy = shared; copy.id = UUID()     // same lines and source from the other machine
        let local = TranslationHistory(versions: [shared, mine], current: mine.id)
        let incoming = TranslationHistory(versions: [copy, theirs], current: theirs.id)
        let merged = TranslationMerge.merge(local: local, incoming: incoming)
        XCTAssertEqual(merged.versions.map(\.source), ["A", "B", "C"])
        XCTAssertEqual(merged.current, mine.id)
    }

    func testIncomingCurrentIsUsedWhenLocalHasNone() {
        let theirs = version("三", "C", 3)
        let merged = TranslationMerge.merge(local: TranslationHistory(), incoming: TranslationHistory(versions: [theirs], current: theirs.id))
        XCTAssertEqual(merged.current, theirs.id)
    }
}
