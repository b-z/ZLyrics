// ZLyrics · MPL-2.0

import Foundation

/// Moving lyrics and translations to another Mac: export everything into one .zip, import it on
/// the other side. Import merges and never overwrites: lyrics the Mac already has stay as they
/// are, translation versions from both sides are kept (the same version only once), and the version
/// in use stays the local one. API keys are never exported.
enum Backup {
    struct Report: Equatable {
        var newLyrics = 0
        var keptLyrics = 0
        var songsWithNewTranslations = 0
        var newVersions = 0

        var summary: String {
            var parts = [String(localized: "新增 \(newLyrics) 首歌词")]
            if keptLyrics > 0 { parts.append(String(localized: "\(keptLyrics) 首本机已有、保留本机的")) }
            parts.append(String(localized: "\(songsWithNewTranslations) 首歌合并进 \(newVersions) 个译文版本"))
            return parts.joined(separator: String(localized: "，")) + String(localized: "。")
        }
    }

    enum Failure: LocalizedError {
        case notABackup, tool(String)
        var errorDescription: String? {
            switch self {
            case .notABackup: return String(localized: "这不是 ZLyrics 导出的备份文件。")
            case .tool(let m): return m
            }
        }
    }

    private static let fm = FileManager.default
    private static var translationsDir: URL { TranslationStore.directory }
    private static let settingsKeys = ["noLyricsTrackIDs", PrefKey.cantoneseSongs, PrefKey.cantoneseArtists]

    // MARK: Export

    /// Writes the backup to `url` (a .zip) and returns how many songs it holds.
    static func export(to url: URL) throws -> (lyrics: Int, translations: Int) {
        let stage = fm.temporaryDirectory.appendingPathComponent("ZLyrics-export-\(UUID().uuidString)/ZLyrics 备份", isDirectory: true)
        defer { try? fm.removeItem(at: stage.deletingLastPathComponent()) }
        let lyrics = try copyFiles(from: LyricsStore.directory, ext: "lrcx", to: stage.appendingPathComponent("lyrics"))
        let translations = try copyFiles(from: translationsDir, ext: "json", to: stage.appendingPathComponent("translations"))
        var settings: [String: Any] = [:]
        for key in settingsKeys { if let v = UserDefaults.standard.object(forKey: key) { settings[key] = v } }
        try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
            .write(to: stage.appendingPathComponent("settings.json"))
        let manifest: [String: Any] = [
            "format": "zlyrics-backup", "version": 1,
            "app": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            "date": ISO8601DateFormatter().string(from: Date()), "lyrics": lyrics, "translations": translations,
        ]
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
            .write(to: stage.appendingPathComponent("manifest.json"))
        try? fm.removeItem(at: url)
        try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", stage.path, url.path])
        return (lyrics, translations)
    }

    private static func copyFiles(from dir: URL, ext: String, to dest: URL) throws -> Int {
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        var n = 0
        for f in files where f.pathExtension == ext {
            try fm.copyItem(at: f, to: dest.appendingPathComponent(f.lastPathComponent))
            n += 1
        }
        return n
    }

    // MARK: Import

    static func importArchive(_ url: URL) throws -> Report {
        let tmp = fm.temporaryDirectory.appendingPathComponent("ZLyrics-import-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tmp) }
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        try run("/usr/bin/ditto", ["-x", "-k", url.path, tmp.path])
        // The folder that has manifest.json (the zip holds one top folder).
        guard let root = fm.enumerator(at: tmp, includingPropertiesForKeys: nil)?
                .compactMap({ $0 as? URL }).first(where: { $0.lastPathComponent == "manifest.json" })?.deletingLastPathComponent(),
              let data = try? Data(contentsOf: root.appendingPathComponent("manifest.json")),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              manifest["format"] as? String == "zlyrics-backup" else { throw Failure.notABackup }

        var report = Report()
        // Lyrics: only what this Mac does not have.
        try fm.createDirectory(at: LyricsStore.directory, withIntermediateDirectories: true)
        for f in (try? fm.contentsOfDirectory(at: root.appendingPathComponent("lyrics"), includingPropertiesForKeys: nil)) ?? []
        where f.pathExtension == "lrcx" {
            let target = LyricsStore.directory.appendingPathComponent(f.lastPathComponent)
            if fm.fileExists(atPath: target.path) { report.keptLyrics += 1; continue }
            try fm.copyItem(at: f, to: target)
            report.newLyrics += 1
        }
        // Translations: versions merged song by song.
        try fm.createDirectory(at: translationsDir, withIntermediateDirectories: true)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        for f in (try? fm.contentsOfDirectory(at: root.appendingPathComponent("translations"), includingPropertiesForKeys: nil)) ?? []
        where f.pathExtension == "json" {
            guard let incoming = try? decoder.decode(TranslationHistory.self, from: Data(contentsOf: f)) else { continue }
            let target = translationsDir.appendingPathComponent(f.lastPathComponent)
            let local = (try? decoder.decode(TranslationHistory.self, from: Data(contentsOf: target))) ?? TranslationHistory()
            let merged = TranslationMerge.merge(local: local, incoming: incoming)
            let added = merged.versions.count - local.versions.count
            guard merged != local else { continue }
            try encoder.encode(merged).write(to: target, options: .atomic)
            if added > 0 { report.songsWithNewTranslations += 1; report.newVersions += added }
        }
        // Per-song marks: union, the local choice wins.
        if let data = try? Data(contentsOf: root.appendingPathComponent("settings.json")),
           let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let d = UserDefaults.standard
            if let ids = settings["noLyricsTrackIDs"] as? [String] {
                let local = d.stringArray(forKey: "noLyricsTrackIDs") ?? []
                d.set(local + ids.filter { !local.contains($0) }, forKey: "noLyricsTrackIDs")
            }
            for key in [PrefKey.cantoneseSongs, PrefKey.cantoneseArtists] {
                guard let incoming = settings[key] as? [String: Bool] else { continue }
                let local = d.dictionary(forKey: key) as? [String: Bool] ?? [:]
                d.set(local.merging(incoming) { mine, _ in mine }, forKey: key)
            }
        }
        return report
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let err = Pipe()
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw Failure.tool(String(localized: "打包或解包失败：\(msg.prefix(200))"))
        }
    }
}

/// Two histories of one song's translations, merged: every version once (same id, or same
/// lines and source), oldest first; the local version in use stays in use.
enum TranslationMerge {
    static func merge(local: TranslationHistory, incoming: TranslationHistory) -> TranslationHistory {
        var result = local
        for v in incoming.versions {
            let known = result.versions.contains { $0.id == v.id || ($0.pairs == v.pairs && $0.source == v.source) }
            if !known { result.versions.append(v) }
        }
        result.versions.sort { $0.date < $1.date }
        if result.current == nil, let c = incoming.current, result.versions.contains(where: { $0.id == c }) {
            result.current = c
        }
        // Keep within the limit, dropping the oldest but never the one in use.
        while result.versions.count > TranslationStore.maxVersions,
              let i = result.versions.firstIndex(where: { $0.id != result.current }) {
            result.versions.remove(at: i)
        }
        return result
    }
}
