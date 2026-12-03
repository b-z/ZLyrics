// ZLyrics · MPL-2.0

import XCTest
@testable import ZLyrics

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
