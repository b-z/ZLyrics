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

    /// `reference`: the player's own (small) cover. The same song comes out as a single, on an
    /// album, on a compilation — each with its own cover — so with a reference only the release
    /// whose cover looks the same is taken.
    static func cover(title: String, artist: String, duration: TimeInterval?, reference: NSImage?) async -> NSImage? {
        let key = "\(title)|\(artist)|\(reference == nil ? "-" : "ref")"
        if let hit = lock.withLock({ cache[key] }) { return hit }
        var found: NSImage?
        // Japanese titles are best served by the Japan store, Chinese by Taiwan, the rest by the US.
        let stores = title.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) } ? ["JP", "TW", "US"]
            : TitleLookup.containsEastAsian(title + artist) ? ["TW", "JP", "US"] : ["US", "JP"]
        var tried = Set<String>()
        search: for store in stores {
            for art in await search(title: title, artist: artist, duration: duration, store: store) where tried.insert(art).inserted {
                if let reference {
                    guard tried.count <= 8,
                          let small = await download(art, size: 120),
                          let d = ArtworkMatch.difference(small, reference) else { continue }
                    NSLog("ZLyrics artwork: candidate differs by \(Int(d))")
                    guard d < ArtworkMatch.threshold else { continue }
                }
                if let image = await download(art, size: 1000) { found = image; break search }
            }
        }
        lock.withLock {
            // Covers are big: keep only the last few songs'.
            if cache.count >= 12, let old = cache.keys.first(where: { $0 != key }) { cache.removeValue(forKey: old) }
            cache[key] = found
        }
        return found
    }

    /// Matching results' artwork URLs (the 100 px ones), best first.
    private static func search(title: String, artist: String, duration: TimeInterval?, store: String) async -> [String] {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            .init(name: "term", value: "\(artist) \(base(title))"),
            .init(name: "country", value: store),
            .init(name: "entity", value: "song"),
            .init(name: "limit", value: "15"),
        ]
        guard let url = comps.url else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("ZLyrics", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["results"],
              let json = try? JSONSerialization.data(withJSONObject: list),
              let results = try? JSONDecoder().decode([Result].self, from: json) else { return [] }
        let wantTitle = norm(base(title)), wantArtist = norm(artist)
        var ranked: [(url: String, score: Double)] = []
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
            ranked.append((art, score))
        }
        return ranked.sorted { $0.score > $1.score }.map(\.url)
    }

    private static func download(_ art: String, size: Int) async -> NSImage? {
        guard let url = URL(string: art.replacingOccurrences(of: "100x100bb", with: "\(size)x\(size)bb")),
              let (data, response) = try? await URLSession.shared.data(from: url),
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

/// Whether two covers are the same picture (at any resolution): both shrunk to 12×12 and
/// compared colour by colour.
enum ArtworkMatch {
    /// Mean difference per channel (0–255) below which two covers count as the same.
    static let threshold = 30.0

    static func pixelWidth(_ image: NSImage) -> Int {
        image.representations.map(\.pixelsWide).max() ?? Int(image.size.width)
    }

    static func difference(_ a: NSImage, _ b: NSImage) -> Double? {
        guard let pa = thumbnail(a), let pb = thumbnail(b) else { return nil }
        var sum = 0.0, n = 0.0
        for i in stride(from: 0, to: pa.count, by: 4) {
            for c in 0..<3 { sum += abs(Double(pa[i + c]) - Double(pb[i + c])) }
            n += 3
        }
        return sum / n
    }

    private static func thumbnail(_ image: NSImage) -> [UInt8]? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let n = 12
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &pixels, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        // Centre square, so a letterboxed or wider picture still lines up.
        let w = CGFloat(cg.width), h = CGFloat(cg.height), side = min(w, h)
        let crop = cg.cropping(to: CGRect(x: (w - side) / 2, y: (h - side) / 2, width: side, height: side)) ?? cg
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: n, height: n))
        return pixels
    }
}
