// ZLyrics · MPL-2.0

import SwiftUI
import Combine
import LyricsService

enum LyricsState: Equatable {
    case idle            // nothing playing
    case searching
    case loaded
    case notFound        // nothing reliable; candidates may still exist
    case disabled        // the user said this track has no lyrics
}

enum ManualImportError: Error {
    case noLyrics, empty
    case unreadable(expected: Int, got: Int)
    case tooFew(Int, of: Int)

    var message: String {
        switch self {
        case .noLyrics: return "现在没有歌词。"
        case .empty: return "先把翻译结果贴进来。"
        case .unreadable(let e, let g): return "认不出编号：这首歌有 \(e) 行，贴进来的是 \(g) 行。请让它按「编号. 译文」的格式重新输出。"
        case .tooFew(let n, let total): return "只对上了 \(n) / \(total) 行，可能贴错了歌或者回答被截断了。"
        }
    }
}

enum TranslationState: Equatable {
    case idle
    case running(String)          // engine name
    case failed(String)           // message
}

/// Which engine a translation request may use.
enum TranslationRoute: Hashable {
    case auto                 // free AI, then ask before paid, then on-device
    case free(AIProvider)
    case paid
    case local
}

/// The single source of truth: what plays, its lyrics, translation and display state.
@MainActor
final class AppModel: ObservableObject {

    static let shared = AppModel()

    let player = NowPlayingService()

    @Published private(set) var lyrics: Lyrics?
    @Published private(set) var lyricsState: LyricsState = .idle
    @Published private(set) var candidates: [Lyrics] = []
    @Published private(set) var searchingCandidates = false
    @Published private(set) var translationState: TranslationState = .idle
    /// Line being sung, updated by a light ticker; views animate the rest with TimelineView.
    @Published private(set) var currentIndex: Int?
    /// Bumped whenever the lyrics object is changed in place (translation, offset).
    @Published private(set) var revision = 0
    @Published private(set) var language: String?
    /// The current song is sung in Cantonese (show 粤拼 instead of nothing for Chinese lyrics).
    @Published private(set) var isCantonese = false
    /// The original-script title when the player only reported a romanised one (see TitleLookup).
    @Published private(set) var originalTitle: String?
    /// A colour from the current cover, for the highlight when it follows the cover.
    @Published private(set) var artworkAccent: Color?
    /// A sharper cover from the iTunes catalogue, when the song is found there.
    @Published private(set) var hiResArtwork: NSImage?
    private var artworkTask: Task<Void, Never>?

    /// The cover to show: the sharp one if found, else the player's.
    var artwork: NSImage? { hiResArtwork ?? player.artwork }
    /// Every translation kept for this song, and the one shown.
    @Published private(set) var translations = TranslationHistory()

    private var cancellables = Set<AnyCancellable>()
    private var loadTask: Task<Void, Never>?
    private var translateTask: Task<Void, Never>?
    private var romajiCache: [Int: String] = [:]

    private init() {
        Prefs.register()
        player.$track
            .removeDuplicates { $0?.id == $1?.id }
            .sink { [weak self] track in self?.trackChanged(track) }
            .store(in: &cancellables)
        player.$artwork
            .sink { [weak self] image in
                guard let self, self.hiResArtwork == nil else { return }
                self.artworkAccent = image.flatMap(ArtworkColor.accent)
            }
            .store(in: &cancellables)
        player.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &cancellables)
        Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.tick() }
            .store(in: &cancellables)
    }

    /// The highlight colour: the cover's when `auto` and it has one, else the chosen one.
    func accent(_ hex: String, auto: Bool) -> Color {
        if auto, let artworkAccent { return artworkAccent }
        return Color(hex: hex)
    }

    // MARK: Timing

    var track: NowPlayingTrack? { player.track }

    /// Seconds into the track at `date`, with the lyrics' offset applied.
    func position(at date: Date = Date()) -> TimeInterval {
        player.clock.position(at: date) + (lyrics?.timeDelay ?? 0)
    }

    private func tick() {
        guard let lyrics else {
            if currentIndex != nil { currentIndex = nil }
            return
        }
        let index = lyrics.lineIndex(at: position())
        if index != currentIndex { currentIndex = index }
    }

    // MARK: Loading

    private func trackChanged(_ track: NowPlayingTrack?) {
        loadTask?.cancel()
        translateTask?.cancel()
        lyrics = nil
        candidates = []
        currentIndex = nil
        romajiCache = [:]
        language = nil
        isCantonese = false
        originalTitle = nil
        hiResArtwork = nil
        artworkTask?.cancel()
        translations = TranslationHistory()
        translationState = .idle
        guard let track else { lyricsState = .idle; return }
        fetchHiResArtwork(for: track)
        if LyricsStore.isMarkedNoLyrics(track) { lyricsState = .disabled; return }
        if let cached = LyricsStore.load(for: track) {
            use(cached, for: track, save: false)
            return
        }
        lyricsState = .searching
        loadTask = Task { [weak self] in
            // Wait for the duration to arrive; browsers report it a moment after the title.
            try? await Task.sleep(for: .milliseconds(600))
            guard let self, !Task.isCancelled, let current = self.track, current.id == track.id else { return }
            let romanised = searchInfo(title: current.title, artist: current.artist)
            var info = romanised
            if let original = await TitleLookup.originalTitle(title: romanised.title, artist: romanised.artist, duration: current.duration) {
                guard !Task.isCancelled, self.track?.id == track.id else { return }
                self.originalTitle = original
                info = searchInfo(title: original, artist: current.artist)
            }
            var results = await LyricsSearch.search(info, duration: current.duration)
            if results.isEmpty && info != romanised {
                results = await LyricsSearch.search(romanised, duration: current.duration)
            }
            guard !Task.isCancelled, self.track?.id == track.id else { return }
            self.candidates = results
            if let best = results.first, best.isGoodEnoughForAutoSelection {
                self.use(best, for: current, save: true)
            } else {
                self.lyricsState = .notFound
            }
        }
    }

    private func use(_ new: Lyrics, for track: NowPlayingTrack, save: Bool) {
        let lang = LyricsLanguage.detect(new)
        if lang == "ja", !new.lines.contains(where: { $0.attachments.furigana != nil }) {
            new.generateFurigana()
        }
        lyrics = new
        language = lang
        isCantonese = Self.cantonese(lang, new, track)
        lyricsState = .loaded
        romajiCache = [:]
        let restored = loadTranslations(for: track, lyrics: new)
        revision += 1
        if save || restored { LyricsStore.save(new, for: track) }
        if Prefs.autoTranslate { translateIfNeeded() }
    }

    /// Looks the song up for a sharp cover (after the original title is known, if there is one).
    private func fetchHiResArtwork(for track: NowPlayingTrack) {
        artworkTask = Task { [weak self] in
            // The player's own cover can come a moment after the track; it is the reference.
            for _ in 0..<12 {
                try? await Task.sleep(for: .milliseconds(250))
                if self?.player.artwork != nil { break }
            }
            guard let self, !Task.isCancelled, self.track?.id == track.id else { return }
            let source = self.player.artwork
            let sourcePixels = source.map(ArtworkMatch.pixelWidth) ?? 0
            NSLog("ZLyrics artwork: player gives \(sourcePixels) px")
            // Sharp enough already: the player's cover is always the right one.
            if sourcePixels >= 600 { return }
            let romanised = searchInfo(title: track.title, artist: track.artist)
            var title = romanised.title
            if let original = await TitleLookup.originalTitle(title: romanised.title, artist: romanised.artist, duration: track.duration) {
                title = original
            }
            // Only the release whose cover looks like the player's (see ArtworkLookup).
            guard let image = await ArtworkLookup.cover(title: title, artist: romanised.artist, duration: track.duration,
                                                        reference: self.player.artwork ?? source),
                  !Task.isCancelled, self.track?.id == track.id else { return }
            self.hiResArtwork = image
            self.artworkAccent = ArtworkColor.accent(from: image)
        }
    }

    /// The title and artist the automatic search used for the current track.
    var autoSearchInfo: SearchInfo? {
        track.map { searchInfo(title: originalTitle ?? $0.title, artist: $0.artist) }
    }

    /// The title to show: the original script if the player gave only a romanisation.
    var displayTitle: String {
        guard let track else { return "" }
        if let originalTitle { return originalTitle }
        if !TitleLookup.containsEastAsian(track.title), let t = lyrics?.idTags[.title], TitleLookup.containsEastAsian(t) { return t }
        return track.title
    }

    /// Looks for candidates again (the fix-lyrics window), optionally with the user's own words.
    func searchCandidates(title: String? = nil, artist: String? = nil) {
        guard let track, var info = autoSearchInfo, !searchingCandidates else { return }
        if let title, !title.trimmingCharacters(in: .whitespaces).isEmpty { info.title = title.trimmingCharacters(in: .whitespaces) }
        if let artist { info.artist = artist.trimmingCharacters(in: .whitespaces) }
        searchingCandidates = true
        candidates = []
        Task {
            let results = await LyricsSearch.search(info, duration: track.duration)
            guard self.track?.id == track.id else { return }
            self.candidates = results
            self.searchingCandidates = false
        }
    }

    func choose(_ candidate: Lyrics) {
        guard let track else { return }
        LyricsStore.setMarkedNoLyrics(track, false)
        translateTask?.cancel()
        translationState = .idle
        candidate.offset = lyrics?.offset ?? 0
        use(candidate, for: track, save: true)
    }

    func markNoLyrics() {
        guard let track else { return }
        LyricsStore.setMarkedNoLyrics(track, true)
        LyricsStore.remove(for: track)
        lyrics = nil
        lyricsState = .disabled
    }

    func reload() {
        guard let track else { return }
        LyricsStore.setMarkedNoLyrics(track, false)
        trackChanged(track)
    }

    // MARK: Offset

    /// Positive: lyrics come earlier.
    var offset: TimeInterval { lyrics?.timeDelay ?? 0 }

    func setOffset(_ seconds: TimeInterval, save: Bool = true) {
        guard let lyrics, let track else { return }
        lyrics.offset = Int((seconds * 1000).rounded())
        revision += 1
        if save { LyricsStore.save(lyrics, for: track) }
    }

    /// "Now": the user heard line `index` start right now.
    func syncLine(_ index: Int) {
        guard let lyrics, lyrics.lines.indices.contains(index) else { return }
        let raw = player.clock.position()
        setOffset(lyrics.lines[index].position - raw)
    }

    // MARK: Translation

    var needsTranslation: Bool {
        guard let lyrics else { return false }
        return !hasTranslation(lyrics) && language != "zh"
    }

    /// Some line actually carries a Chinese translation (a tag alone can be empty, or another language).
    var hasTranslation: Bool { lyrics.map(hasTranslation) ?? false }

    private func hasTranslation(_ lyrics: Lyrics) -> Bool {
        lyrics.lines.contains { Self.translationText($0) != nil }
    }

    func translateIfNeeded() {
        guard needsTranslation else { return }
        translate(force: false)
    }

    /// Free AI first (Groq, then OpenRouter's free models). If they all fail: ask before the paid
    /// model (with a price estimate); the dialog also offers the on-device translator.
    /// Without a paid model the on-device translator is the last resort.
    /// Another `route` uses that engine only. Each success is kept as a new version.
    func translate(force: Bool, route: TranslationRoute = .auto) {
        guard let lyrics, let track, language != "zh" else { return }
        if case .running = translationState { return }
        if !force && hasTranslation(lyrics) { return }
        let indices = translatableIndices(lyrics)
        guard !indices.isEmpty else { return }
        let texts = indices.map { lyrics.lines[$0].content.trimmingCharacters(in: .whitespaces) }
        var free: [LyricsTranslator] = []
        var paidAvailable = false
        var local: LyricsTranslator?
        switch route {
        case .auto:
            if Prefs.useAI {
                for p in AIProvider.allCases where p.apiKey != nil && !Prefs.models(p).isEmpty { free.append(AITranslator.free(p)) }
            }
            paidAvailable = Prefs.useAI && Prefs.allowPaid && AIProvider.openrouter.apiKey != nil
            local = Prefs.useAppleTranslation ? AppleTranslator() : nil
        case .free(let p):
            free = [AITranslator.free(p)]
        case .paid:
            paidAvailable = true
        case .local:
            local = AppleTranslator()
        }
        guard !free.isEmpty || paidAvailable || local != nil else {
            translationState = .failed("没有可用的翻译方式。到「设置 › 翻译」里填 API key 或打开本机翻译。")
            return
        }
        let lang = language
        translateTask = Task { [weak self] in
            var errors: [String] = []
            @MainActor func attempt(_ engine: LyricsTranslator) async -> Bool {
                guard let self, !Task.isCancelled else { return true }
                self.translationState = .running(engine.name)
                do {
                    let result = try await engine.translate(title: track.title, artist: track.artist, lines: texts, sourceLanguage: lang)
                    guard !Task.isCancelled, self.lyrics === lyrics else { return true }
                    var byLine: [Int: String] = [:]
                    for (k, text) in result.lines where indices.indices.contains(k) { byLine[indices[k]] = text }
                    self.addVersion(source: result.by, byLine: byLine, lyrics: lyrics, track: track)
                    self.translationState = .idle
                    return true
                } catch {
                    errors.append("\(engine.name)：" + ((error as? TranslationFailure)?.message ?? error.localizedDescription))
                    return false
                }
            }
            for engine in free {
                if await attempt(engine) { return }
            }
            var useLocal = local != nil
            if paidAvailable, !Task.isCancelled {
                self?.translationState = .running("等你确认")
                let reason = route == .paid ? "你选了用付费模型重新翻译。"
                    : errors.isEmpty ? "还没有设置免费渠道。" : errors.joined(separator: "\n")
                switch await PaidConfirmation.ask(title: track.title, lines: texts, reason: reason, localAvailable: local != nil) {
                case .paid:
                    if await attempt(AITranslator.paidModel) { return }
                case .local:
                    break
                case .skip:
                    useLocal = false
                    if route == .paid {
                        self?.translationState = .idle
                        return
                    }
                    errors.append("没有翻译（你选了这次不翻译）。")
                }
            }
            if useLocal, let local, await attempt(local) { return }
            guard let self, !Task.isCancelled else { return }
            self.translationState = .failed(errors.joined(separator: "\n"))
        }
    }

    func cancelTranslation() {
        translateTask?.cancel()
        translationState = .idle
    }

    /// Lines worth translating: enabled, not empty, not a credit line.
    func translatableIndices(_ lyrics: Lyrics) -> [Int] {
        lyrics.lines.indices.filter {
            let t = lyrics.lines[$0].content.trimmingCharacters(in: .whitespaces)
            return lyrics.lines[$0].enabled && !t.isEmpty && !LyricsLanguage.isCredit(t)
        }
    }

    /// Replaces the lyrics' translation with `byLine` (line index → text) and saves the .lrcx.
    private func writeTranslation(_ byLine: [Int: String], to lyrics: Lyrics) {
        let tag = LyricsLine.Attachments.Tag.translation(languageCode: "zh-Hans")
        let old = lyrics.metadata.attachmentTags.filter { $0.isTranslation }
        for i in lyrics.lines.indices {
            for t in old { lyrics.lines[i].attachments[t] = nil }
        }
        lyrics.metadata.attachmentTags.subtract(old)
        guard !byLine.isEmpty else { return }
        for (i, text) in byLine where lyrics.lines.indices.contains(i) {
            lyrics.lines[i].attachments[tag] = text
        }
        lyrics.metadata.attachmentTags.insert(tag)
    }

    /// The lyrics' current translation as pairs, in song order.
    private func pairs(of lyrics: Lyrics) -> [TranslationVersion.Pair] {
        translatableIndices(lyrics).compactMap { i in
            guard let t = Self.translationText(lyrics.lines[i]) else { return nil }
            return .init(original: lyrics.lines[i].content.trimmingCharacters(in: .whitespaces), translation: t)
        }
    }

    /// `version` laid onto the lyrics' lines (line index → text).
    private func lines(of version: TranslationVersion, in lyrics: Lyrics) -> [Int: String] {
        let indices = translatableIndices(lyrics)
        let matched = version.match(indices.map { lyrics.lines[$0].content })
        var byLine: [Int: String] = [:]
        for (k, m) in zip(indices, matched) {
            if let m, !version.pairs[m].translation.isEmpty { byLine[k] = version.pairs[m].translation }
        }
        return byLine
    }

    /// Reads the kept versions. The lyrics' own translation (from the source, or an older app)
    /// becomes a version if it is not one yet; lyrics without one get the version in use.
    /// Returns whether the lyrics were changed.
    private func loadTranslations(for track: NowPlayingTrack, lyrics: Lyrics) -> Bool {
        var history = TranslationStore.load(for: track)
        defer { translations = history }
        let existing = pairs(of: lyrics)
        if !existing.isEmpty {
            if let same = history.versions.first(where: { $0.pairs == existing }) {
                if history.current != same.id {
                    history.current = same.id
                    TranslationStore.save(history, for: track)
                }
            } else {
                let version = TranslationVersion(source: lyrics.sourceName == "本地" ? "已有译文" : "已有译文 · \(lyrics.sourceName)", pairs: existing)
                history.versions.append(version)
                history.current = version.id
                TranslationStore.save(history, for: track)
            }
            return false
        }
        guard let current = history.currentVersion else { return false }
        let byLine = lines(of: current, in: lyrics)
        guard !byLine.isEmpty else { return false }
        writeTranslation(byLine, to: lyrics)
        return true
    }

    // MARK: Manual translation (ChatGPT and the like)

    /// A prompt to paste into any chatbot: the song's lines, numbered, and how to answer.
    func manualTranslationPrompt() -> String? {
        guard let lyrics, let track else { return nil }
        let indices = translatableIndices(lyrics)
        guard !indices.isEmpty else { return nil }
        let numbered = indices.enumerated().map { n, i in
            "\(n + 1). \(lyrics.lines[i].content.trimmingCharacters(in: .whitespaces))"
        }
        return """
        把下面这首歌的歌词逐行翻译成简体中文。歌名：\(displayTitle)，歌手：\(track.artist)。

        要求：
        - 一共 \(indices.count) 行，按原来的编号逐行输出，格式是「编号. 译文」，每行一句，不要合并或拆分。
        - 译文要自然、像中文歌词，保留原意和语气；人名、专有名词可以保留原文。
        - 只输出译文这 \(indices.count) 行，不要原文、注释、标题或代码块。

        \(numbered.joined(separator: "\n"))
        """
    }

    /// Reads a chatbot's answer to `manualTranslationPrompt()` and keeps it as a new version.
    /// Numbered lines ("12. …", "12、…") go to their line; without numbers the lines are taken in
    /// order when the count fits. Returns how many lines were filled, or why nothing was.
    func importManualTranslation(_ text: String, source: String = "手动粘贴") -> Result<Int, ManualImportError> {
        guard let lyrics, let track else { return .failure(.noLyrics) }
        let indices = translatableIndices(lyrics)
        let rows = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") }
        let numbered = try! NSRegularExpression(pattern: #"^\**\s*(\d{1,3})\s*[\.．、:：\)）]\**\s*(.*)$"#)
        var byLine: [Int: String] = [:]
        for row in rows {
            let ns = row as NSString
            guard let m = numbered.firstMatch(in: row, range: NSRange(location: 0, length: ns.length)),
                  let n = Int(ns.substring(with: m.range(at: 1))), (1...indices.count).contains(n) else { continue }
            let t = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { byLine[indices[n - 1]] = t }
        }
        if byLine.isEmpty && rows.count == indices.count {
            for (n, row) in rows.enumerated() { byLine[indices[n]] = row }
        }
        guard !byLine.isEmpty else {
            return .failure(rows.isEmpty ? .empty : .unreadable(expected: indices.count, got: rows.count))
        }
        // Too few lines means the wrong song or a cut-off answer.
        guard byLine.count * 2 >= indices.count else { return .failure(.tooFew(byLine.count, of: indices.count)) }
        addVersion(source: source, byLine: byLine, lyrics: lyrics, track: track)
        translationState = .idle
        return .success(byLine.count)
    }

    private func addVersion(source: String, byLine: [Int: String], lyrics: Lyrics, track: NowPlayingTrack) {
        writeTranslation(byLine, to: lyrics)
        var history = translations
        let version = TranslationVersion(source: source, pairs: pairs(of: lyrics))
        history.versions.append(version)
        // Keep the newest; the one in use is the new one, so it stays.
        while history.versions.count > TranslationStore.maxVersions { history.versions.removeFirst() }
        history.current = version.id
        commit(history, lyrics: lyrics, track: track)
    }

    private func commit(_ history: TranslationHistory, lyrics: Lyrics, track: NowPlayingTrack) {
        translations = history
        TranslationStore.save(history, for: track)
        romajiCache = [:]
        revision += 1
        LyricsStore.save(lyrics, for: track)
    }

    /// Shows version `id` (nil: no translation).
    func useTranslation(_ id: UUID?) {
        guard let lyrics, let track else { return }
        var history = translations
        if let id, let version = history.versions.first(where: { $0.id == id }) {
            writeTranslation(lines(of: version, in: lyrics), to: lyrics)
            history.current = id
        } else {
            writeTranslation([:], to: lyrics)
            history.current = nil
        }
        commit(history, lyrics: lyrics, track: track)
    }

    /// Deletes a version; if it was shown, the newest remaining one is shown instead.
    func deleteTranslation(_ id: UUID) {
        guard let lyrics, let track else { return }
        var history = translations
        history.versions.removeAll { $0.id == id }
        if history.current == id {
            history.current = history.versions.last?.id
            writeTranslation(history.currentVersion.map { lines(of: $0, in: lyrics) } ?? [:], to: lyrics)
        }
        commit(history, lyrics: lyrics, track: track)
    }

    /// Rows for the translation window: each translatable line with `version`'s text for it.
    func translationRows(_ id: UUID) -> [(line: Int, original: String, translation: String)] {
        guard let lyrics, let version = translations.versions.first(where: { $0.id == id }) else { return [] }
        let indices = translatableIndices(lyrics)
        let matched = version.match(indices.map { lyrics.lines[$0].content })
        return zip(indices, matched).map { i, m in
            (i, lyrics.lines[i].content.trimmingCharacters(in: .whitespaces), m.map { version.pairs[$0].translation } ?? "")
        }
    }

    /// Changes one line of a version (by hand). Repeats of the line change with it.
    func editTranslation(_ id: UUID, line: Int, text: String) {
        guard let lyrics, let track, lyrics.lines.indices.contains(line),
              let v = translations.versions.firstIndex(where: { $0.id == id }) else { return }
        var history = translations
        let original = lyrics.lines[line].content.trimmingCharacters(in: .whitespaces)
        let key = TranslationVersion.key(original)
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        var found = false
        for p in history.versions[v].pairs.indices where TranslationVersion.key(history.versions[v].pairs[p].original) == key {
            history.versions[v].pairs[p].translation = trimmed
            found = true
        }
        if !found {
            // Insert in song order: after the last pair of an earlier line.
            let indices = translatableIndices(lyrics)
            let matched = history.versions[v].match(indices.map { lyrics.lines[$0].content })
            let before = zip(indices, matched).filter { $0.0 < line }.compactMap(\.1).max()
            history.versions[v].pairs.insert(.init(original: original, translation: trimmed), at: (before ?? -1) + 1)
        }
        guard history != translations else { return }
        history.versions[v].edited = true
        if history.current == id {
            writeTranslation(lines(of: history.versions[v], in: lyrics), to: lyrics)
        }
        commit(history, lyrics: lyrics, track: track)
    }

    /// Copies a version so it can be edited while the original stays.
    @discardableResult
    func duplicateTranslation(_ id: UUID) -> UUID? {
        guard let lyrics, let track, let version = translations.versions.first(where: { $0.id == id }) else { return nil }
        var history = translations
        let copy = TranslationVersion(source: "\(version.source)（副本）", edited: version.edited, pairs: version.pairs)
        history.versions.append(copy)
        commit(history, lyrics: lyrics, track: track)
        return copy.id
    }

    // MARK: Line helpers for views

    func translation(of index: Int) -> String? {
        guard let lyrics, lyrics.lines.indices.contains(index) else { return nil }
        return Self.translationText(lyrics.lines[index])
    }

    private static func translationText(_ line: LyricsLine) -> String? {
        line.attachments.translation(languageCodeCandidate: ["zh-Hans", "zh", nil]).flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: Cantonese

    /// Marked per song, else remembered per singer, else guessed from colloquial characters.
    /// Titles that say they are the Mandarin version are never Cantonese.
    private static func cantonese(_ lang: String?, _ lyrics: Lyrics, _ track: NowPlayingTrack) -> Bool {
        guard lang == "zh" else { return false }
        let d = UserDefaults.standard
        if let marked = (d.dictionary(forKey: PrefKey.cantoneseSongs) as? [String: Bool])?[track.id] { return marked }
        if track.title.range(of: "國語|国语|普通話|普通话|Mandarin", options: [.regularExpression, .caseInsensitive]) != nil { return false }
        if let singer = (d.dictionary(forKey: PrefKey.cantoneseArtists) as? [String: Bool])?[artistKey(track)] { return singer }
        return Jyutping.looksCantonese(lyrics.lines.map(\.content))
    }

    private static func artistKey(_ track: NowPlayingTrack) -> String {
        searchInfo(title: track.title, artist: track.artist).artist.lowercased().trimmingCharacters(in: .whitespaces)
    }

    /// Marks the current song as Cantonese or not; the singer's other songs follow.
    func setCantonese(_ on: Bool) {
        guard let track, language == "zh" else { return }
        let d = UserDefaults.standard
        var songs = d.dictionary(forKey: PrefKey.cantoneseSongs) as? [String: Bool] ?? [:]
        songs[track.id] = on
        d.set(songs, forKey: PrefKey.cantoneseSongs)
        let key = Self.artistKey(track)
        if !key.isEmpty {
            var artists = d.dictionary(forKey: PrefKey.cantoneseArtists) as? [String: Bool] ?? [:]
            artists[key] = on
            d.set(artists, forKey: PrefKey.cantoneseArtists)
        }
        isCantonese = on
        romajiCache = [:]
        revision += 1
    }

    /// Diagnostics only: treat the current Chinese song as Cantonese without remembering it.
    func previewCantonese() {
        guard language == "zh" else { return }
        isCantonese = true
        revision += 1
    }

    /// Which reading to draw above the characters, given the user's toggles.
    func ruby(furigana: Bool, jyutping: Bool) -> RubyKind? {
        if language == "ja" && furigana { return .furigana }
        if isCantonese && jyutping { return .jyutping }
        return nil
    }

    /// A romanised line: romaji for Japanese, pronunciation-based romanisation for Korean, 粤拼 for Cantonese.
    func romaji(of index: Int) -> String? {
        guard language == "ja" || language == "ko" || isCantonese, let lyrics, lyrics.lines.indices.contains(index) else { return nil }
        if let cached = romajiCache[index] { return cached }
        let content = lyrics.lines[index].content
        let r = language == "ja" ? Reading.romaji(content) : language == "ko" ? Hangul.romanize(content) : Jyutping.line(content)
        romajiCache[index] = r
        return r
    }

    /// Index of the next enabled line after `index`.
    func nextIndex(after index: Int?) -> Int? {
        guard let lyrics else { return nil }
        let start = (index ?? -1) + 1
        guard start < lyrics.lines.count else { return nil }
        return lyrics.lines[start...].firstIndex { $0.enabled && !$0.content.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    func previousIndex(before index: Int?) -> Int? {
        guard let lyrics, let index, index > 0 else { return nil }
        return lyrics.lines[..<index].lastIndex { $0.enabled && !$0.content.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}
