// ZLyrics · MPL-2.0
// Readings: rime-cantonese (https://github.com/rime/rime-cantonese), CC BY 4.0, by CanCLID.

import Foundation

/// Cantonese romanisation (粤拼) for lyric lines.
enum Jyutping {
    /// "字<TAB>jyutping" and "詞語<TAB>syllables…" from Resources/jyutping.tsv (Traditional characters).
    private static let table: [String: String] = {
        guard let url = Bundle.main.url(forResource: "jyutping", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var table: [String: String] = [:]
        table.reserveCapacity(48_000)
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            guard let tab = line.firstIndex(of: "\t") else { continue }
            table[String(line[..<tab])] = String(line[line.index(after: tab)...])
        }
        return table
    }()

    private static let longestWord = 6
    private static var cache: [String: [String?]] = [:]
    private static let lock = NSLock()

    /// One syllable per character of `text` (nil for anything that is not a Han character).
    /// Simplified text is looked up through its Traditional form; words are matched longest first,
    /// so polyphones follow the word they are in (銀行 → ngan4 hong4, 行人 → hang4 jan4).
    static func syllables(_ text: String) -> [String?] {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[text] { return hit }
        let original = Array(text)
        var chars = original
        if let traditional = text.applyingTransform(StringTransform(rawValue: "Hans-Hant"), reverse: false),
           traditional.count == original.count {
            chars = Array(traditional)
        }
        var result = [String?](repeating: nil, count: chars.count)
        var i = 0
        while i < chars.count {
            guard isHan(chars[i]) else { i += 1; continue }
            var matched = false
            var length = min(longestWord, chars.count - i)
            while length >= 2 {
                let piece = chars[i..<(i + length)]
                if piece.allSatisfy(isHan), let reading = table[String(piece)] {
                    let parts = reading.split(separator: " ").map(String.init)
                    if parts.count == length {
                        for k in 0..<length { result[i + k] = parts[k] }
                        i += length
                        matched = true
                        break
                    }
                }
                length -= 1
            }
            if !matched {
                result[i] = table[String(chars[i])]
                i += 1
            }
        }
        if cache.count > 20000 { cache.removeAll() }
        cache[text] = result
        return result
    }

    /// The whole line romanised, e.g. "ngo5 bun2 jan4".
    static func line(_ text: String) -> String {
        syllables(text).compactMap { $0 }.joined(separator: " ")
    }

    /// Segments for ruby display: each Han character with its syllable; other runs without.
    static func segments(_ text: String) -> [(text: String, ruby: String?)] {
        let chars = Array(text)
        let readings = syllables(text)
        var result: [(String, String?)] = []
        var plain = ""
        for (c, r) in zip(chars, readings) {
            if let r {
                if !plain.isEmpty { result.append((plain, nil)); plain = "" }
                result.append((String(c), r))
            } else {
                plain.append(c)
            }
        }
        if !plain.isEmpty { result.append((plain, nil)) }
        return result
    }

    static func isHan(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0x3400...0x9FFF).contains(v) || (0xF900...0xFAFF).contains(v) || (0x20000...0x3134F).contains(v)
    }

    /// Characters that only written Cantonese uses. Lyrics written in standard Chinese have none,
    /// so a song can still be marked Cantonese by hand.
    private static let colloquial = Set("嘅咗冇喺唔佢哋啲嚟睇乜嘢噉咁嗰啱攞搵揾諗谂冧咩喎囉啰瞓攰嘥嘞諗嚿揸郁")

    /// Whether the lines look like written Cantonese.
    static func looksCantonese(_ lines: [String]) -> Bool {
        var hits = 0
        for line in lines {
            for c in line where colloquial.contains(c) {
                hits += 1
                if hits >= 3 { return true }
            }
        }
        return false
    }
}
