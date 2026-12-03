// ZLyrics · MPL-2.0

import Foundation

/// YouTube Music often reports only a romanised title ("Ito (Crystal Symphonic Concert …)") for a
/// Japanese song, which lyrics sources cannot find. This looks the song up in Apple's public
/// iTunes catalogue (Japan store) and returns its original title ("糸 (Live at …)") when the
/// romanisation and the length agree.
enum TitleLookup {
    private static var cache: [String: String?] = [:]
    private static let lock = NSLock()

    /// The original-script title, or nil if the title is not a romanisation of one.
    static func originalTitle(title: String, artist: String, duration: TimeInterval?) async -> String? {
        guard !title.isEmpty, !containsEastAsian(title) else { return nil }
        let key = "\(title)|\(artist)"
        if let hit = lock.withLock({ cache[key] }) { return hit }
        let found = await lookup(title: title, artist: artist, duration: duration)
        lock.withLock {
            if cache.count >= 5000 { cache.removeAll() }
            cache[key] = found
        }
        return found
    }

    private struct Result: Decodable {
        let trackName: String?
        let artistName: String?
        let trackTimeMillis: Double?
    }

    private static func lookup(title: String, artist: String, duration: TimeInterval?) async -> String? {
        let base = baseTitle(title)
        guard !base.isEmpty else { return nil }
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            .init(name: "term", value: "\(artist) \(base)"),
            .init(name: "country", value: "JP"),
            .init(name: "entity", value: "song"),
            .init(name: "limit", value: "25"),
            .init(name: "lang", value: "ja_jp"),
        ]
        guard let url = comps.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.setValue("ZLyrics", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let results = try? JSONDecoder().decode([String: [Result]].self, from: data.replacingNonResults())["results"]
        else { return nil }

        let wanted = normalize(base)
        let wantedArtist = nameWords(artist)
        var best: (name: String, score: Double)?
        for r in results {
            // The song's own title must be in Japanese (not "Lemon(「アンナチュラル」より)").
            guard let name = r.trackName, containsEastAsian(baseTitle(name)) else { continue }
            let titleMatch = ratio(wanted, normalize(Reading.romaji(baseTitle(name))))
            // Name readings are unreliable too (石野田 → "koku noda"), so one shared word will do.
            let artistMatch = !wantedArtist.isDisjoint(with: nameWords(Reading.romaji(r.artistName ?? "")))
            let diff = duration.flatMap { d in r.trackTimeMillis.map { abs($0 / 1000 - d) } }
            let sameLength = (diff ?? 99) <= 2
            // Readings are ambiguous (春夏秋冬 tokenises as "harunatsu akifuyu", ビーナス as
            // "biinasu"), so a close length or the same singer can vouch for a looser match.
            guard titleMatch >= 0.75 || (titleMatch >= 0.6 && sameLength) || (artistMatch && sameLength) else { continue }
            var score = titleMatch + (artistMatch ? 0.2 : 0)
            if let diff { score += diff <= 2 ? 0.3 : (diff <= 6 ? 0.1 : -0.2) }
            score -= Double(name.count) * 0.002 // prefer the plain title over "(Piano Ver.)"
            if score > (best?.score ?? -1) { best = (name, score) }
        }
        if let best { NSLog("ZLyrics: \"\(title)\" is \"\(best.name)\" (iTunes)") }
        return best?.name
    }

    /// The title before any bracket or dash note: "Shunkashuutou -shiki No Uta- (…)" → "Shunkashuutou".
    private static func baseTitle(_ s: String) -> String {
        let cut = s.range(of: #"\s*[\(\[（【〔~～〜]|\s+-|\s*-\s"#, options: .regularExpression)?.lowerBound ?? s.endIndex
        let t = String(s[..<cut]).trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? s.trimmingCharacters(in: .whitespaces) : t
    }

    /// Lowercase letters only, macrons folded, long vowels shortened (ū/uu/ou → u/o), so that
    /// YouTube's "Shunkashuutou" and the tokenizer's "shunkashūtō" compare equal.
    private static func normalize(_ s: String) -> String {
        var t = s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .lowercased().filter { $0.isLetter && $0.isASCII }
        for (long, short) in [("ou", "o"), ("oo", "o"), ("uu", "u"), ("aa", "a"), ("ii", "i"), ("ee", "e")] {
            t = t.replacingOccurrences(of: long, with: short)
        }
        return t
    }

    /// Romanised name words of 4+ letters: "Natsuyo Ishinoda" → {natsuyo, ishinoda}.
    private static func nameWords(_ s: String) -> Set<String> {
        Set(s.split(whereSeparator: { !$0.isLetter }).map { normalize(String($0)) }.filter { $0.count >= 4 })
    }

    /// 1 − edit distance / longer length.
    private static func ratio(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        var row = Array(0...y.count)
        for i in 1...x.count {
            var prev = row[0]
            row[0] = i
            for j in 1...y.count {
                let cur = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (x[i - 1] == y[j - 1] ? 0 : 1))
                prev = cur
            }
        }
        return 1 - Double(row[y.count]) / Double(max(x.count, y.count))
    }

    static func containsEastAsian(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
    }
}

private extension Data {
    /// iTunes returns {"resultCount": n, "results": [...]}; keep only "results" for decoding.
    func replacingNonResults() -> Data {
        guard let obj = try? JSONSerialization.jsonObject(with: self) as? [String: Any],
              let results = obj["results"],
              let data = try? JSONSerialization.data(withJSONObject: ["results": results]) else { return self }
        return data
    }
}
