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

enum TranslationState: Equatable {
    case idle
    case running(String)          // engine name
    case failed(String)           // message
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
        player.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &cancellables)
        Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.tick() }
            .store(in: &cancellables)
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
        translationState = .idle
        guard let track else { lyricsState = .idle; return }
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
        revision += 1
        if save { LyricsStore.save(new, for: track) }
        if Prefs.autoTranslate { translateIfNeeded() }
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
        return lyrics.translationTag == nil && language != "zh"
    }

    func translateIfNeeded() {
        guard needsTranslation else { return }
        translate(force: false)
    }

    /// Free AI first (Groq, then OpenRouter's free models). If they all fail: ask before the paid
    /// model (with a price estimate); the dialog also offers the on-device translator.
    /// Without a paid model the on-device translator is the last resort.
    func translate(force: Bool) {
        guard let lyrics, let track, language != "zh" else { return }
        if case .running = translationState { return }
        if !force && lyrics.translationTag != nil { return }
        let indices = lyrics.lines.indices.filter {
            let t = lyrics.lines[$0].content.trimmingCharacters(in: .whitespaces)
            return lyrics.lines[$0].enabled && !t.isEmpty && !LyricsLanguage.isCredit(t)
        }
        guard !indices.isEmpty else { return }
        let texts = indices.map { lyrics.lines[$0].content.trimmingCharacters(in: .whitespaces) }
        var free: [LyricsTranslator] = []
        if Prefs.useAI {
            for p in AIProvider.allCases where p.apiKey != nil && !Prefs.models(p).isEmpty { free.append(AITranslator.free(p)) }
        }
        let paidAvailable = Prefs.useAI && Prefs.allowPaid && AIProvider.openrouter.apiKey != nil
        let local: LyricsTranslator? = Prefs.useAppleTranslation ? AppleTranslator() : nil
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
                    self.apply(result, to: indices, of: lyrics, track: track)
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
                let reason = errors.isEmpty ? "还没有设置免费渠道。" : errors.joined(separator: "\n")
                switch await PaidConfirmation.ask(title: track.title, lines: texts, reason: reason, localAvailable: local != nil) {
                case .paid:
                    if await attempt(AITranslator.paidModel) { return }
                case .local:
                    break
                case .skip:
                    useLocal = false
                    errors.append("没有翻译（你选了这次不翻译）。")
                }
            }
            if useLocal, let local, await attempt(local) { return }
            guard let self, !Task.isCancelled else { return }
            self.translationState = .failed(errors.joined(separator: "\n"))
        }
    }

    private func apply(_ result: [Int: String], to indices: [Int], of lyrics: Lyrics, track: NowPlayingTrack) {
        let tag = LyricsLine.Attachments.Tag.translation(languageCode: "zh-Hans")
        let old = lyrics.metadata.attachmentTags.filter { $0.isTranslation }
        for i in lyrics.lines.indices {
            for t in old { lyrics.lines[i].attachments[t] = nil }
        }
        for (k, text) in result where indices.indices.contains(k) {
            lyrics.lines[indices[k]].attachments[tag] = text
        }
        lyrics.metadata.attachmentTags.subtract(old)
        lyrics.metadata.attachmentTags.insert(tag)
        revision += 1
        LyricsStore.save(lyrics, for: track)
    }

    // MARK: Line helpers for views

    func translation(of index: Int) -> String? {
        guard let lyrics, lyrics.lines.indices.contains(index) else { return nil }
        let line = lyrics.lines[index]
        return line.attachments.translation(languageCodeCandidate: ["zh-Hans", "zh", nil]).flatMap { $0.isEmpty ? nil : $0 }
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

    /// A romanised line: romaji for Japanese, 粤拼 for Cantonese.
    func romaji(of index: Int) -> String? {
        guard language == "ja" || isCantonese, let lyrics, lyrics.lines.indices.contains(index) else { return nil }
        if let cached = romajiCache[index] { return cached }
        let content = lyrics.lines[index].content
        let r = language == "ja" ? Reading.romaji(content) : Jyutping.line(content)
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
