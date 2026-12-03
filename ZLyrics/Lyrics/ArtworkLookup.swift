// ZLyrics · MPL-2.0

import AppKit

/// Players in a browser hand over a small, blurry cover. This finds the song in Apple's public
/// iTunes catalogue and fetches its cover at 1000 px — only when the title and the singer (or
/// the length) agree, so a different song's cover never shows.
enum ArtworkLookup {
    private static var cache: [String: NSImage?] = [:]
    private static let lock = NSLock()

    private struct Result: Decodable {
        let trackName: String?
        let artistName: String?
        let trackTimeMillis: Double?
        let artworkUrl100: String?
    }

    static func cover(title: String, artist: String, duration: TimeInterval?) async -> NSImage? {
        let key = "\(title)|\(artist)"
        if let hit = lock.withLock({ cache[key] }) { return hit }
        var found: NSImage?
        // Japanese titles are best served by the Japan store, Chinese by Taiwan, the rest by the US.
        let stores = title.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) } ? ["JP", "TW", "US"]
            : TitleLookup.containsEastAsian(title + artist) ? ["TW", "JP", "US"] : ["US", "JP"]
        for store in stores {
            if let url = await search(title: title, artist: artist, duration: duration, store: store) {
                found = await download(url)
                if found != nil { break }
            }
        }
        lock.withLock { cache[key] = found }
        return found
    }

    private static func search(title: String, artist: String, duration: TimeInterval?, store: String) async -> URL? {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            .init(name: "term", value: "\(artist) \(base(title))"),
            .init(name: "country", value: store),
            .init(name: "entity", value: "song"),
            .init(name: "limit", value: "15"),
        ]
        guard let url = comps.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("ZLyrics", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["results"],
              let json = try? JSONSerialization.data(withJSONObject: list),
              let results = try? JSONDecoder().decode([Result].self, from: json) else { return nil }
        let wantTitle = norm(base(title)), wantArtist = norm(artist)
        var best: (url: String, score: Double)?
        for r in results {
            guard let art = r.artworkUrl100, let name = r.trackName else { continue }
            let t = norm(base(name)), a = norm(r.artistName ?? "")
            let titleOK = !t.isEmpty && (t == wantTitle || t.contains(wantTitle) || wantTitle.contains(t))
            let artistOK = !a.isEmpty && !wantArtist.isEmpty && (a.contains(wantArtist) || wantArtist.contains(a))
            let diff = duration.flatMap { d in r.trackTimeMillis.map { abs($0 / 1000 - d) } }
            let sameLength = (diff ?? 99) <= 3
            // Two of three must agree: title, singer, length.
            guard [titleOK, artistOK, sameLength].filter({ $0 }).count >= 2 else { continue }
            let score = (titleOK ? 1.0 : 0) + (artistOK ? 1 : 0) + (sameLength ? 1 : 0) - (diff ?? 0) * 0.01
            if score > (best?.score ?? -1) { best = (art, score) }
        }
        return best.flatMap { URL(string: $0.url.replacingOccurrences(of: "100x100bb", with: "1000x1000bb")) }
    }

    private static func download(_ url: URL) async -> NSImage? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return NSImage(data: data)
    }

    /// The title before any bracket or dash note.
    private static func base(_ s: String) -> String {
        let cut = s.range(of: #"\s*[\(\[（【〔~～〜]|\s+-\s"#, options: .regularExpression)?.lowerBound ?? s.endIndex
        let t = String(s[..<cut]).trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? s : t
    }

    /// Letters and digits only, lowercased, Simplified folded to Traditional (周杰伦 = 周杰倫).
    private static func norm(_ s: String) -> String {
        let t = s.applyingTransform(StringTransform(rawValue: "Hans-Hant"), reverse: false) ?? s
        return t.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
