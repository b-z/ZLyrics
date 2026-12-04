// ZLyrics · MPL-2.0

import Foundation

/// How well a lyrics candidate fits the playing song, out of 100, and why.
/// Song title 40, singer 30, length 20, word timing 5, own translation 5; minus 30 when every line
/// comes with its romanisation as an extra line.
struct CandidateScore: Equatable {
    struct Part: Equatable {
        let label: String
        let points: Int
        let max: Int
    }

    let parts: [Part]
    var total: Int { parts.reduce(0) { $0 + $1.points } }

    init(title: String?, artist: String?, length: TimeInterval?,
         wantTitle: String, wantArtist: String, wantLength: TimeInterval?,
         wordTiming: Bool, translation: Bool, interleavedRomanization: Bool = false) {
        let t = LyricsLanguage.normalized(title ?? ""), wt = LyricsLanguage.normalized(wantTitle)
        let a = LyricsLanguage.normalized(artist ?? ""), wa = LyricsLanguage.normalized(wantArtist)
        let titlePoints = t.isEmpty || wt.isEmpty ? 0 : t == wt ? 40 : (t.contains(wt) || wt.contains(t)) ? 28 : 0
        let artistPoints = a.isEmpty || wa.isEmpty ? 0 : a == wa ? 30 : (a.contains(wa) || wa.contains(a)) ? 22 : 0
        var lengthPoints = 8   // unknown on either side: no evidence either way
        if let length, length > 0, let wantLength, wantLength > 0 {
            switch abs(length - wantLength) {
            case ..<1.5: lengthPoints = 20
            case ..<3.5: lengthPoints = 15
            case ..<8: lengthPoints = 8
            default: lengthPoints = 0
            }
        }
        parts = [
            Part(label: String(localized: "歌名"), points: titlePoints, max: 40),
            Part(label: String(localized: "歌手"), points: artistPoints, max: 30),
            Part(label: String(localized: "时长"), points: lengthPoints, max: 20),
            Part(label: String(localized: "逐字"), points: wordTiming ? 5 : 0, max: 5),
            Part(label: String(localized: "自带译文"), points: translation ? 5 : 0, max: 5),
        ] + (interleavedRomanization ? [Part(label: String(localized: "夹着罗马音"), points: -30, max: 0)] : [])
    }

    /// Neither the title nor the singer matches: another song the source returned for loose words.
    var unrelated: Bool { parts[0].points == 0 && parts[1].points == 0 }

    var explanation: String {
        parts.map { "\($0.label) \($0.points)/\($0.max)" }.joined(separator: " · ")
    }
}
