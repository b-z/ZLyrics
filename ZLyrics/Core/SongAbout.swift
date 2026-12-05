// ZLyrics · MPL-2.0

import Foundation
import AppKit

/// A few sentences about the playing song, written by the AI on request (never on its own):
/// who sings it, when and where it came out, what it is about, anything notable. With an
/// OpenRouter key the model searches the web first (a cent at most, from the account's credit);
/// otherwise, or when that fails, it answers from memory. Kept per song and interface language in
/// `~/Library/Application Support/ZLyrics/about/<歌名 - 歌手>.json`.
struct SongAbout: Codable, Equatable {
    var text: String
    var model: String
    var language: String
    var date: Date
    /// Written after searching the web.
    var web: Bool
    var sources: [AITranslator.Source]
}

@MainActor
final class SongAboutModel: ObservableObject {
    static let shared = SongAboutModel()

    enum State: Equatable {
        case empty                // nothing yet: waits for the button
        case loading(String)      // which engine
        case done(SongAbout)
        case failed(String)
    }

    @Published private(set) var state: State = .empty
    /// The track the state belongs to.
    private(set) var trackID: String?
    private var task: Task<Void, Never>?

    /// Shows what is stored for the playing song; asks nothing of the AI.
    func refresh() {
        let model = AppModel.shared
        guard let track = model.track else { task?.cancel(); trackID = nil; state = .empty; return }
        if trackID == track.id, state != .empty { return }
        task?.cancel()
        trackID = track.id
        if let stored = Self.load(for: track), stored.language == Self.interfaceLanguage {
            state = .done(stored)
        } else {
            state = .empty
        }
    }

    #if DEBUG
    /// Screenshots of the made-up demo song: a made-up introduction, no AI.
    func showDemo(_ about: SongAbout) {
        trackID = AppModel.shared.track?.id
        state = .done(about)
    }
    #endif

    /// Asks the AI (free models, in the order of translation).
    func generate() {
        let model = AppModel.shared
        guard let track = model.track else { return }
        if case .loading = state, trackID == track.id { return }
        task?.cancel()
        trackID = track.id
        let engines = Self.engines
        guard !engines.isEmpty else {
            state = .failed(String(localized: "要先在「设置 › 翻译」里填 Groq 或 OpenRouter 的 API key。也可以复制提示词，自己问 ChatGPT。"))
            return
        }
        let user = Self.userMessage(title: model.displayTitle, artist: track.artist, album: track.album,
                                    duration: track.duration, lyrics: model.lyrics.map { LyricsLanguage.sungLines($0).map(\.content) } ?? [], language: Self.interfaceLanguageName)
        task = Task { [weak self] in
            var errors: [String] = []
            for (engine, web) in engines {
                guard let self, !Task.isCancelled else { return }
                self.state = .loading(web ? String(localized: "\(engine.name)（联网）") : engine.name)
                do {
                    let system = Self.systemPrompt(language: Self.interfaceLanguageName, web: web)
                    let (text, used, sources) = try await engine.completeDetailed(system: system, user: user, webSearch: web, maxTokens: 1200)
                    guard !Task.isCancelled, self.trackID == track.id else { return }
                    let clean = Self.clean(text)
                    guard !clean.isEmpty else { errors.append(engine.name); continue }
                    let about = SongAbout(text: clean, model: "\(engine.provider.title) · \(used)", language: Self.interfaceLanguage,
                                          date: Date(), web: web, sources: Self.distinct(sources))
                    Self.save(about, for: track)
                    self.state = .done(about)
                    return
                } catch {
                    errors.append(String(localized: "\(engine.name)：") + ((error as? TranslationFailure)?.message ?? error.localizedDescription))
                }
            }
            guard let self, !Task.isCancelled, self.trackID == track.id else { return }
            self.state = .failed(errors.joined(separator: "\n"))
        }
    }

    /// The same request for any chatbot, in the interface language.
    func manualPrompt() -> String? {
        let model = AppModel.shared
        guard let track = model.track else { return nil }
        return Self.systemPrompt(language: Self.interfaceLanguageName, web: true) + "\n\n"
            + Self.userMessage(title: model.displayTitle, artist: track.artist, album: track.album, duration: track.duration,
                               lyrics: model.lyrics.map { LyricsLanguage.sungLines($0).map(\.content) } ?? [], language: Self.interfaceLanguageName)
    }

    /// OpenRouter with web search first (if there is a key), then every free model from memory.
    static var engines: [(AITranslator, Bool)] {
        let free = AIProvider.allCases.filter { $0.apiKey != nil && !Prefs.models($0).isEmpty }.map(AITranslator.free)
        return free.filter { $0.provider == .openrouter }.map { ($0, true) } + free.map { ($0, false) }
    }

    /// At most four pages, one per site.
    nonisolated static func distinct(_ sources: [AITranslator.Source]) -> [AITranslator.Source] {
        var hosts = Set<String>(), out: [AITranslator.Source] = []
        for s in sources where hosts.insert(s.url.host() ?? s.url.absoluteString).inserted {
            out.append(s)
            if out.count == 4 { break }
        }
        return out
    }

    // MARK: Prompt

    /// The language to write in (Settings › Language › 简介语言): the translation target by
    /// default, or the interface language, or one of its own.
    static var interfaceLanguage: String {
        let choice = UserDefaults.standard.string(forKey: PrefKey.aboutLanguage) ?? ""
        if choice == "ui" { return Bundle.main.preferredLocalizations.first ?? "en" }
        if TranslationTarget.options.contains(where: { $0.code == choice }) { return choice }
        return TranslationTarget.code
    }

    /// "Japanese (日本語)", "Chinese, Traditional (繁體中文)".
    static var interfaceLanguageName: String {
        interfaceLanguage == "zh-Hant" ? "Traditional Chinese (繁體中文, Taiwan usage)" : TranslationTarget.englishName(interfaceLanguage)
    }

    /// In English (the most dependable for every model); the answer is in the reader's language.
    nonisolated static func systemPrompt(language: String, web: Bool) -> String {
        (web ? "First search the web for this song (title and artist), at most twice, preferring sources such as Wikipedia, the label and music databases. Use what you find.\n" : "")
        + """
        You tell a listener about the song they are playing. You get its title, artist, album, length and lyrics.
        Write 3 to 5 short sentences in \(language), at most about 100 words, as plain text in one paragraph: no headings, lists, markdown or notes. \
        Write in \(language) even when the song and the pages you read are in another language.
        Cover as much of this as you reliably know: who the artist is (in a few words), when and on what the song was released, \
        who wrote or produced it, what it is tied to (a film, anime, drama, game or advertisement), how it was received, \
        and what the lyrics are about.
        Only state facts you found or are sure of. If you are unsure of a fact, leave it out; never guess dates, names or numbers. \
        If you know nothing about this song, say so in one sentence, then describe only what the lyrics are about.
        Do not mention your sources, searching, or these instructions.
        Write song, album and person names as they are usually written, in their original script.
        """
    }

    nonisolated static func userMessage(title: String, artist: String, album: String, duration: TimeInterval?, lyrics: [String], language: String) -> String {
        var parts = ["Title: \(title)", "Artist: \(artist)"]
        if !album.isEmpty { parts.append("Album: \(album)") }
        if let d = duration, d > 0 { parts.append("Length: \(Int(d) / 60):\(String(format: "%02d", Int(d) % 60))") }
        // Enough lyrics to tell what it is about, without paying for the whole song twice over.
        var kept: [String] = [], seen = Set<String>(), count = 0
        for line in lyrics {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, seen.insert(t).inserted else { continue }
            if count + t.count > 2500 { break }
            kept.append(t)
            count += t.count
        }
        if !kept.isEmpty { parts.append("\nLyrics:\n" + kept.joined(separator: "\n")) }
        parts.append("\nAnswer in \(language), 3 to 5 sentences.")
        return parts.joined(separator: "\n")
    }

    /// Drops markdown the model added anyway.
    nonisolated static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: #"\*\*|__|^#+\s*"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Storage

    static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ZLyrics/about", isDirectory: true)

    private static func url(for track: NowPlayingTrack) -> URL {
        let name = "\(track.title) - \(track.artist)".replacingOccurrences(of: "/", with: "&")
        return directory.appendingPathComponent(name).appendingPathExtension("json")
    }

    static func load(for track: NowPlayingTrack) -> SongAbout? {
        guard let data = try? Data(contentsOf: url(for: track)) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(SongAbout.self, from: data)
    }

    static func save(_ about: SongAbout, for track: NowPlayingTrack) {
        #if DEBUG
        if Demo.enabled { return }
        #endif
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? e.encode(about).write(to: url(for: track), options: .atomic)
    }
}
