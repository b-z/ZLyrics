// ZLyrics · MPL-2.0

import Foundation

/// One translation of a song: which engine made it, when, and the translated lines.
/// Lines are stored as (original, translation) pairs in song order, so a version still fits after
/// the lyrics are swapped for another copy of the same song with different timing.
struct TranslationVersion: Codable, Identifiable, Equatable {
    var id = UUID()
    var source: String
    var date = Date()
    var edited = false
    var pairs: [Pair]
    /// Translated into (BCP 47); nil in files written before targets existed (Simplified Chinese).
    var language: String? = nil

    struct Pair: Codable, Equatable {
        var original: String
        var translation: String
    }

    /// For each original line, the pair it uses (repeated lines take the repeats in order, and
    /// the last one once they run out).
    func match(_ originals: [String]) -> [Int?] {
        var queues: [String: [Int]] = [:]
        for (i, p) in pairs.enumerated() { queues[Self.key(p.original), default: []].append(i) }
        var used: [String: Int] = [:]
        return originals.map { o in
            let k = Self.key(o)
            guard let q = queues[k], !q.isEmpty else { return nil }
            let n = used[k, default: 0]
            used[k] = n + 1
            return q[min(n, q.count - 1)]
        }
    }

    static func key(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// All translations kept for one song and the one in use (nil: show none).
struct TranslationHistory: Codable, Equatable {
    var versions: [TranslationVersion] = []
    var current: UUID?

    var currentVersion: TranslationVersion? { versions.first { $0.id == current } }
}

/// `~/Library/Application Support/ZLyrics/translations/<歌名 - 歌手>.json`, next to the lyrics' own
/// copy of the version in use (which LyricsX-style readers still see in the .lrcx).
enum TranslationStore {
    static let maxVersions = 30

    static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ZLyrics/translations", isDirectory: true)

    private static func url(for track: NowPlayingTrack) -> URL {
        let name = "\(track.title) - \(track.artist)".replacingOccurrences(of: "/", with: "&")
        return directory.appendingPathComponent(name).appendingPathExtension("json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func load(for track: NowPlayingTrack) -> TranslationHistory {
        guard let data = try? Data(contentsOf: url(for: track)),
              let history = try? decoder.decode(TranslationHistory.self, from: data) else { return TranslationHistory() }
        return history
    }

    static func save(_ history: TranslationHistory, for track: NowPlayingTrack) {
        #if DEBUG
        if Demo.enabled { return }   // the demo song never touches the real store
        #endif
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let target = url(for: track)
            if history.versions.isEmpty {
                try? FileManager.default.removeItem(at: target)
                return
            }
            try encoder.encode(history).write(to: target, options: .atomic)
        } catch {
            NSLog("ZLyrics: saving translations failed: \(error)")
        }
    }
}
