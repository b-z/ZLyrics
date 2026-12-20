// ZLyrics · MPL-2.0
// Adapted from LyricsX's lyricsSearchInfo (https://github.com/b-z/LyricsX, MPL-2.0).

import Foundation

struct SearchInfo: Equatable {
    var title: String
    var artist: String
    /// Came from a video upload (YouTube etc.): its duration says little about the song.
    var isVideo: Bool
    /// The other reading of "A / B" when neither side is the uploader: searched too, results merged.
    var alternative: (title: String, artist: String)?

    static func == (a: SearchInfo, b: SearchInfo) -> Bool {
        a.title == b.title && a.artist == b.artist && a.isVideo == b.isVideo
            && a.alternative?.title == b.alternative?.title && a.alternative?.artist == b.alternative?.artist
    }

    /// The title without subtitles and bracketed notes — "春夏秋冬～四季のうた～（60億の涙セッション）"
    /// → "春夏秋冬" — tried when the full title finds nothing. Nil if it would be the same.
    var shortTitle: String? {
        let t = withoutTitleNotes(title)
        return t.isEmpty || t == title ? nil : t
    }

    /// Title and artist without the English that some apps add after the original:
    /// "진짜 거짓말 True Lies" / "백아연 Baek A Yeon" → "진짜 거짓말" / "백아연". Searched too, as the
    /// sources know the song by its own name. Nil if neither has such a part.
    var nativeScript: (title: String, artist: String)? {
        let t = dropLatinEdges(title), a = dropLatinEdges(artist)
        return t == title && a == artist ? nil : (t, a)
    }
}

/// The title without bracketed notes and subtitles: "Another Day (Another Day)" → "Another Day".
func withoutTitleNotes(_ title: String) -> String {
    var t = title
    for pattern in [#"[\(\[（【〔][^\)\]）】〕]*[\)\]）】〕]"#, #"[～〜~][^～〜~]+[～〜~]"#, #"\s+-[^-]+-\s*$"#] {
        t = t.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
    }
    return t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
}

/// "진짜 거짓말 True Lies" → "진짜 거짓말": Latin-only words at either end of a name that is
/// otherwise in an East Asian script. Words in the middle stay ("나의 Love Song 이야기").
func dropLatinEdges(_ s: String) -> String {
    guard hasEastAsianScript(s) else { return s }
    var words = s.split(separator: " ").map(String.init)
    while let w = words.first, isLatinOnly(w) { words.removeFirst() }
    while let w = words.last, isLatinOnly(w) { words.removeLast() }
    return words.joined(separator: " ")
}

/// Kana, CJK ideographs or Hangul: the song's own script, as opposed to a Latin transliteration.
private func hasEastAsianScript(_ s: String) -> Bool {
    s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
}
private func isLatinOnly(_ s: String) -> Bool {
    s.unicodeScalars.allSatisfy { $0.value < 0x250 || CharacterSet.whitespacesAndNewlines.contains($0) }
}

/// Cleans YouTube-style metadata before searching lyrics:
/// - artist: "Aimer - Topic" → "Aimer", "TaylorSwiftVEVO" → "TaylorSwift", "XX Official Channel" → "XX"
/// - title: drops "(Official Music Video)", "[MV]", "【歌词版】"…, takes the song out of
///   "Artist - Song", "Song | Artist" and "Artist『Song』MV".
/// Titles from music apps (already clean) come back unchanged.
func searchInfo(title rawTitle: String, artist rawArtist: String) -> SearchInfo {
    func trim(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—|｜/／・:：")))
    }
    func strip(_ s: inout String, _ pattern: String) -> Bool {
        let new = s.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        defer { s = new }
        return new != s
    }
    func key(_ s: String) -> String {
        s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }

    var isVideo = false

    var artist = rawArtist
    _ = strip(&artist, #"\s*-\s*Topic$"#)
    if strip(&artist, #"(?<=\S)VEVO$"#) { isVideo = true }
    _ = strip(&artist, #"\s*(?:Official(?:\s+YouTube)?(?:\s+Channel)?|公式(?:チャンネル)?|官方(?:频道|頻道)?)$"#)
    artist = trim(artist)
    if artist.isEmpty { artist = trim(rawArtist) }

    let videoWords = #"\b(?:official\s+)?(?:music\s+video|lyric\s+video|video|m/?v|p/?v|4k|hd|full\s+ver(?:sion)?\.?)\b|(?:ミュージック\s*ビデオ|视频|視頻)"#
    let otherWords = #"\b(?:official(?:\s+audio)?|audio|lyrics?|visuali[sz]er|hq|remaster(?:ed)?(?:\s+\d{4})?)\b|(?:歌词|歌詞|动态歌词|字幕|中字|官方|公式|高音质|高音質|无损|無損)"#
    let open = #"[\(\[【（〔〖]"#, close = #"[\)\]】）〕〗]"#, inside = #"[^\(\)\[\]【】（）〔〕〖〗]*?"#
    var title = rawTitle
    if strip(&title, "\\s*" + open + inside + "(?:" + videoWords + ")" + inside + close) { isVideo = true }
    _ = strip(&title, "\\s*" + open + inside + "(?:" + otherWords + ")" + inside + close)
    // Notes about the performance, not the song: 【女性、ピアノ】, (Covered by …), [弾き語り], (Acoustic ver.)
    let performanceWords = #"(?:cover(?:ed)?|カバー|歌ってみた|弾いてみた|弾き語り|ピアノ|piano|ギター|guitar|acoustic|アコースティック|instrumental|inst\.?|off\s*vocal|カラオケ|karaoke|女性|男性|キー|key|ver\.?|version|live|ライブ|翻唱|钢琴|鋼琴|吉他|[、,])"#
    _ = strip(&title, "\\s*" + open + inside + performanceWords + inside + close)
    if strip(&title, #"\s*[-–|｜]?\s*(?:official\s+)?(?:music\s+video|lyric\s+video|video|mv|m/v|pv)\s*$"#) { isVideo = true }
    _ = strip(&title, #"\s+-\s+(?:\d{4}\s+)?remaster(?:ed)?(?:\s+\d{4})?(?:\s+version)?\s*$"#)
    title = trim(title)

    if let r = title.range(of: #"[『「【]([^』」】]+)[』」】]"#, options: .regularExpression) {
        let inner = String(title[r]).dropFirst().dropLast()
        let outside = title.replacingCharacters(in: r, with: " ")
        let artistKey = key(artist)
        if isVideo || trim(outside).isEmpty || (!artistKey.isEmpty && key(outside).contains(artistKey)) {
            title = trim(String(inner))
        }
    }

    let dash = title.components(separatedBy: " - "), endash = title.components(separatedBy: " – ")
    let bar = title.components(separatedBy: CharacterSet(charactersIn: "|｜"))
    let slash = title.components(separatedBy: " / ").count == 2 ? title.components(separatedBy: " / ") : title.components(separatedBy: " ／ ")
    let parts = dash.count == 2 ? dash : endash.count == 2 ? endash : bar.count == 2 ? bar : slash.count == 2 ? slash : []
    var alternative: (title: String, artist: String)?
    if parts.count == 2 {
        let left = trim(parts[0]), right = trim(parts[1])
        let a = key(artist), l = key(left), r = key(right)
        func matches(_ x: String) -> Bool { !x.isEmpty && !a.isEmpty && (x.contains(a) || a.contains(x)) }
        if matches(l) && !right.isEmpty {
            title = right
        } else if matches(r) && !left.isEmpty {
            title = left
        } else if !isVideo && parts != slash && hasEastAsianScript(left) != hasEastAsianScript(right)
                    && isLatinOnly(hasEastAsianScript(left) ? right : left) {
            // YouTube Music: "春夏秋冬～四季のうた～ - Shunkashuutou -shiki No Uta-" — keep the original script.
            title = hasEastAsianScript(left) ? left : right
        } else if (isVideo || slash.count == 2) && !left.isEmpty && !right.isEmpty {
            // "Artist - Song" on a video; "A / B" could be either way round, so try both.
            if slash.count == 2 && parts == slash { alternative = (left, right) }
            artist = left
            title = right
        }
    }

    title = trim(title)
    if title.isEmpty { title = trim(rawTitle) }
    return SearchInfo(title: title, artist: artist, isVideo: isVideo, alternative: alternative)
}
