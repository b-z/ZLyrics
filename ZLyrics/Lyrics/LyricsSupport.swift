// ZLyrics · MPL-2.0

import Foundation
import Combine
import NaturalLanguage
import LyricsService

// MARK: - Language

enum LyricsLanguage {
    /// Language code of the sung lines: "ja", "ko", "zh", or what NaturalLanguage guesses.
    static func detect(_ lyrics: Lyrics) -> String? {
        let sung = sungLines(lyrics).map(\.content)
        guard !sung.isEmpty else { return nil }
        var kana = 0, hangul = 0, han = 0
        for line in sung {
            var hasKana = false, hasHangul = false, hasHan = false
            for s in line.unicodeScalars {
                switch s.value {
                case 0x3040...0x30FF, 0x31F0...0x31FF: hasKana = true
                case 0xAC00...0xD7AF, 0x1100...0x11FF: hasHangul = true
                case 0x4E00...0x9FFF: hasHan = true
                default: break
                }
            }
            if hasKana { kana += 1 }
            if hasHangul { hangul += 1 }
            if hasHan { han += 1 }
        }
        if kana > 0 && kana * 5 >= sung.count { return "ja" }
        if hangul > 0 && hangul * 5 >= sung.count { return "ko" }
        if han * 10 >= sung.count * 6 { return "zh" }
        let r = NLLanguageRecognizer()
        r.processString(sung.joined(separator: "\n"))
        return r.dominantLanguage?.rawValue
    }

    static func isChinese(_ lyrics: Lyrics) -> Bool { detect(lyrics) == "zh" }

    /// The locale whose glyph forms suit these lyrics. One Han code point is drawn differently in
    /// Simplified Chinese, Traditional (Taiwan / Hong Kong), Japanese and Korean; without a locale
    /// the system picks by its own language list (Japanese forms on a Japanese Mac).
    /// nil: no Han characters to choose for (Latin scripts).
    static func textLocale(language: String?, lyrics: Lyrics, cantonese: Bool) -> Locale? {
        switch language {
        case "ja": return Locale(identifier: "ja")
        case "ko": return Locale(identifier: "ko")
        case "zh":
            guard isTraditional(sungLines(lyrics).map(\.content).joined()) else { return Locale(identifier: "zh-Hans") }
            return Locale(identifier: cantonese ? "zh-HK" : "zh-Hant")
        default: return nil
        }
    }

    /// Translations are in the target language.
    static var translationLocale: Locale { TranslationTarget.locale }

    /// More characters that exist only in Traditional than only in Simplified.
    static func isTraditional(_ text: String) -> Bool {
        let han = text.filter { $0.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) } }
        guard !han.isEmpty else { return false }
        func changed(_ transform: String) -> Int {
            guard let out = han.applyingTransform(StringTransform(transform), reverse: false),
                  out.count == han.count else { return 0 }
            return zip(han, out).filter { $0 != $1 }.count
        }
        return changed("Hant-Hans") > changed("Hans-Hant")
    }

    /// Lines that are sung: enabled, non-empty, not credits such as "作词：…".
    static func sungLines(_ lyrics: Lyrics) -> [LyricsLine] {
        lyrics.lines.filter { line in
            let t = line.content.trimmingCharacters(in: .whitespaces)
            return line.enabled && !t.isEmpty && !isCredit(t)
        }
    }

    /// Removes a heading such as "JEWEL - 濱崎步 (浜崎あゆみ)" from the top of the lyrics: among
    /// the first lines, one that names the song and also the singer (or is "<song> - <someone>").
    /// It is not sung, so it should not be highlighted, read out or translated.
    static func dropTitleLines(_ lyrics: Lyrics, title: String, artist: String) {
        let t = normalized(title), a = normalized(artist)
        guard !t.isEmpty else { return }
        var checked = 0
        lyrics.lines.removeAll { line in
            let text = line.content.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, checked < 4 else { return false }
            checked += 1
            let n = normalized(text)
            guard n.contains(t) else { return false }
            let namesSinger = !a.isEmpty && n.contains(a)
            let isHeading = text.range(of: #"\S\s+[-–—]\s+\S"#, options: .regularExpression) != nil
            return namesSinger || (isHeading && n.count > t.count)
        }
    }

    /// Letters and digits only, lowercased, Simplified folded to Traditional.
    static func normalized(_ s: String) -> String {
        let t = s.applyingTransform(StringTransform(rawValue: "Hans-Hant"), reverse: false) ?? s
        return t.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func isCredit(_ text: String) -> Bool {
        text.range(of: #"^(作词|作曲|编曲|词|曲|作詞|編曲|制作人|監督|Lyrics|Composer|Arranger|Producer)\s*[：:]"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }
}

extension Lyrics {
    var translationTag: LyricsLine.Attachments.Tag? {
        metadata.attachmentTags.first { $0.isTranslation }
    }

    var hasWordTiming: Bool {
        lines.contains { $0.attachments.timetag != nil }
    }

    /// Each Japanese, Chinese or Korean line is followed by its romanisation as a separate line
    /// at the same time (some LRCLIB uploads): the desktop shows the two in turn, badly.
    var interleavesRomanization: Bool {
        Self.interleavesRomanization(lines.map { ($0.position, $0.content) })
    }

    static func interleavesRomanization(_ lines: [(time: TimeInterval, text: String)]) -> Bool {
        func eastAsian(_ s: String) -> Bool {
            s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
        }
        func latin(_ s: String) -> Bool {
            let letters = s.unicodeScalars.filter { CharacterSet.letters.contains($0) }
            return letters.count >= 3 && letters.allSatisfy { $0.value < 0x250 }
        }
        var asian = 0, paired = 0
        for (k, line) in lines.enumerated() where eastAsian(line.text) {
            asian += 1
            // Its romanisation: the next line, within a moment.
            if k + 1 < lines.count, abs(lines[k + 1].time - line.time) < 0.6, latin(lines[k + 1].text) { paired += 1 }
        }
        return paired >= 3 && Double(paired) >= Double(asian) * 0.3
    }

    var sourceName: String {
        switch metadata.service {
        case .netease?: return String(localized: "网易云音乐")
        case .qq?: return String(localized: "QQ 音乐")
        case .kugou?: return String(localized: "酷狗")
        case .lrclib?: return "LRCLIB"
        case .gecimi?: return String(localized: "歌词迷")
        case .syair?: return "Syair"
        case nil: return String(localized: "本地")
        }
    }
}

// MARK: - Store

/// Lyrics files: ~/Music/ZLyrics/<title> - <artist>.lrcx, with ~/Music/LyricsX as a read-only
/// fallback so lyrics (and translations) saved by LyricsX keep working.
enum LyricsStore {
    static let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/ZLyrics", isDirectory: true)
    static let legacyDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/LyricsX", isDirectory: true)

    static func fileName(title: String, artist: String) -> String {
        "\(title) - \(artist).lrcx".replacingOccurrences(of: "/", with: "&")
    }

    static func load(for track: NowPlayingTrack) -> Lyrics? {
        let name = fileName(title: track.title, artist: track.artist)
        for dir in [directory, legacyDirectory] {
            let url = dir.appendingPathComponent(name)
            if let text = try? String(contentsOf: url, encoding: .utf8), let lyrics = Lyrics(text) {
                return lyrics
            }
        }
        return nil
    }

    static func save(_ lyrics: Lyrics, for track: NowPlayingTrack) {
        #if DEBUG
        if Demo.enabled { return }   // the demo song never touches the real store
        #endif
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(fileName(title: track.title, artist: track.artist))
            try lyrics.description.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSLog("ZLyrics: saving lyrics failed: \(error)")
        }
    }

    static func remove(for track: NowPlayingTrack) {
        let url = directory.appendingPathComponent(fileName(title: track.title, artist: track.artist))
        try? FileManager.default.removeItem(at: url)
    }

    // Tracks the user said have no lyrics.
    private static let noLyricsKey = "noLyricsTrackIDs"
    static func isMarkedNoLyrics(_ track: NowPlayingTrack) -> Bool {
        (UserDefaults.standard.stringArray(forKey: noLyricsKey) ?? []).contains(track.id)
    }
    static func setMarkedNoLyrics(_ track: NowPlayingTrack, _ value: Bool) {
        var ids = UserDefaults.standard.stringArray(forKey: noLyricsKey) ?? []
        ids.removeAll { $0 == track.id }
        if value { ids.append(track.id) }
        UserDefaults.standard.set(ids, forKey: noLyricsKey)
    }
}

// MARK: - Search

enum LyricsSearch {
    /// Searches every enabled source and returns candidates, best first. If the full title finds
    /// nothing, tries once more without its subtitle and bracketed notes. `titleOnly`: if that
    /// still finds nothing, search by the title alone (a wrong or differently written artist name
    /// makes some sources return nothing); the scores then show which candidates fit.
    static func search(_ info: SearchInfo, duration: TimeInterval?, titleOnly: Bool = false) async -> [Lyrics] {
        if let alt = info.alternative {
            // "A / B": search both readings and keep every distinct result, best first.
            var other = info
            other.title = alt.title
            other.artist = alt.artist
            other.alternative = nil
            var first = info
            first.alternative = nil
            async let a = search(first, duration: duration, titleOnly: titleOnly)
            async let b = search(other, duration: duration, titleOnly: titleOnly)
            var merged = await a
            for l in await b where !merged.contains(where: { $0.lines.map(\.content) == l.lines.map(\.content) }) {
                merged.append(l)
            }
            return ranked(merged)
        }
        var results = await searchOnce(info, duration: duration)
        if results.isEmpty, let short = info.shortTitle {
            var retry = info
            retry.title = short
            results = await searchOnce(retry, duration: duration)
        }
        if results.isEmpty, titleOnly, !info.artist.isEmpty {
            var retry = info
            retry.artist = ""
            results = await searchOnce(retry, duration: duration)
        }
        return results
    }

    /// Best first. Lyrics with their romanisation interleaved as extra lines go after all others.
    static func ranked(_ results: [Lyrics]) -> [Lyrics] {
        results.map { ($0, $0.interleavesRomanization) }
            .sorted { $0.1 != $1.1 ? !$0.1 : $0.0.quality > $1.0.quality }
            .map(\.0)
    }

    private static func searchOnce(_ info: SearchInfo, duration: TimeInterval?) async -> [Lyrics] {
        let services = LyricsProviders.Service.allCases.filter { !Prefs.disabledServices.contains($0.rawValue) }
        let provider = LyricsProviders.Group(service: services)
        let request = LyricsSearchRequest(
            searchTerm: .info(title: info.title, artist: info.artist),
            duration: info.isVideo ? 0 : (duration ?? 0),
            limit: 5)
        final class Box { var cancellable: AnyCancellable?; var results: [Lyrics] = [] }
        let box = Box()
        return await withCheckedContinuation { continuation in
            box.cancellable = provider.lyricsPublisher(request: request)
                .timeout(.seconds(15), scheduler: DispatchQueue.main)
                .receive(on: DispatchQueue.main)
                .sink(receiveCompletion: { completion in
                    NSLog("ZLyrics: search \(info.title) / \(info.artist): \(box.results.count) results, \(completion)")
                    let sorted = ranked(box.results)
                    box.cancellable = nil
                    continuation.resume(returning: sorted)
                }, receiveValue: { lyrics in
                    // The same lyrics often come back several times (one source, several search hits).
                    let text = lyrics.lines.map(\.content).joined(separator: "\n")
                    if !box.results.contains(where: { $0.lines.map(\.content).joined(separator: "\n") == text }) {
                        box.results.append(lyrics)
                    }
                })
        }
    }
}

// MARK: - Timing

extension Lyrics {
    /// Index of the line being sung at `position` (seconds into the track, offset applied).
    func lineIndex(at position: TimeInterval) -> Int? {
        self[position].currentLineIndex
    }

    /// How many characters of line `index` have been sung at `position` (fractional).
    func sungCharacters(line index: Int, at position: TimeInterval) -> Double {
        let line = lines[index]
        let count = Double(line.content.count)
        let elapsed = position - line.position
        guard elapsed > 0, count > 0 else { return 0 }
        if let tags = line.attachments.timetag?.tags, !tags.isEmpty {
            var previous = (index: 0, time: 0.0)
            for tag in tags {
                if elapsed < tag.time {
                    let span = tag.time - previous.time
                    let f = span > 0 ? (elapsed - previous.time) / span : 1
                    return min(count, Double(previous.index) + f * Double(tag.index - previous.index))
                }
                previous = (tag.index, tag.time)
            }
            return min(count, Double(previous.index))
        }
        // No word timing: spread over the line, at most 80% of the gap to the next line.
        let nextStart = lines[(index + 1)...].first(where: \.enabled)?.position ?? (line.position + 5)
        let duration = max(0.8, (nextStart - line.position) * 0.8)
        return min(count, elapsed / duration * count)
    }
}

// MARK: - Japanese reading

enum Reading {
    /// Romaji for a Japanese line ("kimi no namae wo …").
    static func romaji(_ text: String) -> String { JapaneseReading.romaji(text) }

    /// Segments of a line with their furigana (nil for kana, punctuation, Latin).
    static func segments(_ line: LyricsLine) -> [(text: String, ruby: String?)] {
        let chars = Array(line.content)
        guard let furigana = line.attachments.furigana, !furigana.attributes.isEmpty else {
            return [(line.content, nil)]
        }
        var result: [(String, String?)] = []
        var cursor = 0
        for attr in furigana.attributes.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            let r = attr.range.clamped(to: 0..<chars.count)
            guard r.lowerBound >= cursor, !r.isEmpty else { continue }
            if r.lowerBound > cursor { result.append((String(chars[cursor..<r.lowerBound]), nil)) }
            result.append((String(chars[r]), attr.content))
            cursor = r.upperBound
        }
        if cursor < chars.count { result.append((String(chars[cursor...]), nil)) }
        return result
    }
}
