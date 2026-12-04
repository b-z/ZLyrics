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
        case .noLyrics: return String(localized: "现在没有歌词。")
        case .empty: return String(localized: "先把翻译结果贴进来。")
        case .unreadable(let e, let g): return String(localized: "认不出编号：这首歌有 \(e) 行，贴进来的是 \(g) 行。请让它按「编号. 译文」的格式重新输出。")
        case .tooFew(let n, let total): return String(localized: "只对上了 \(n) / \(total) 行，可能贴错了歌或者回答被截断了。")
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

    /// Swapping the lyrics (another search result, a fix) moves the current line along at once,
    /// so no view ever reads an index from the old copy, which may have more lines.
    @Published private(set) var lyrics: Lyrics? {
        didSet {
            let index = lyrics.flatMap { $0.lineIndex(at: position()) }
            if index != currentIndex { currentIndex = index }
        }
    }
    @Published private(set) var lyricsState: LyricsState = .idle
    @Published private(set) var candidates: [Lyrics] = []
    @Published private(set) var searchingCandidates = false
    /// Set only by AppModel and its extensions.
    @Published var translationState: TranslationState = .idle
    /// Line being sung, updated by a light ticker; views animate the rest with TimelineView.
    @Published private(set) var currentIndex: Int?
    /// Bumped whenever the lyrics object is changed in place (translation, offset).
    /// Set only by AppModel and its extensions.
    @Published var revision = 0
    @Published private(set) var language: String?
    /// The current song is sung in Cantonese (show 粤拼 instead of nothing for Chinese lyrics).
    @Published private(set) var isCantonese = false {
        didSet { textLocale = lyrics.flatMap { LyricsLanguage.textLocale(language: language, lyrics: $0, cantonese: isCantonese) } }
    }
    /// Locale for drawing the lyric text, so Han characters take the right regional forms.
    @Published private(set) var textLocale: Locale?
    /// The original-script title when the player only reported a romanised one (see TitleLookup).
    @Published private(set) var originalTitle: String?
    /// A colour from the current cover, for the highlight when it follows the cover.
    /// Set only by AppModel and its extensions.
    @Published var artworkAccent: Color?
    /// A sharper cover from the iTunes catalogue, when the song is found there.
    /// Set only by AppModel and its extensions.
    @Published var hiResArtwork: NSImage?
    var artworkTask: Task<Void, Never>?

    /// The cover to show: the sharp one if found, else the player's.
    var artwork: NSImage? { hiResArtwork ?? player.artwork }
    /// Every translation kept for this song, and the one shown.
    /// Set only by AppModel and its extensions.
    @Published var translations = TranslationHistory()

    private var cancellables = Set<AnyCancellable>()
    private var loadTask: Task<Void, Never>?
    var translateTask: Task<Void, Never>?
    var romajiCache: [Int: String] = [:]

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
        #if DEBUG
        if Demo.enabled, let demo = Demo.lyrics() { use(demo, for: track, save: false); return }
        #endif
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
        LyricsLanguage.dropTitleLines(new, title: track.title, artist: track.artist)
        let lang = LyricsLanguage.detect(new)
        // Always our own readings: older copies carry the tokenizer's mistakes (昨日 ずおり).
        if lang == "ja" { JapaneseReading.annotate(new) }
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
        #if DEBUG
        // The demo song is made up: offer its own lyrics, so the search window has something to show.
        if Demo.enabled, let lyrics { candidates = [lyrics]; searchingCandidates = false; return }
        #endif
        Task {
            let results = await LyricsSearch.search(info, duration: track.duration, titleOnly: true)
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

    // MARK: Line helpers for views

    func translation(of index: Int) -> String? {
        guard let lyrics, lyrics.lines.indices.contains(index) else { return nil }
        return Self.translationText(lyrics.lines[index])
    }

    static func translationText(_ line: LyricsLine) -> String? {
        line.attachments.translation(languageCodeCandidate: TranslationTarget.tagCodes()).flatMap { $0.isEmpty ? nil : $0 }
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
    /// A Chinese song is read one way: Cantonese songs take 粤拼, the rest pinyin.
    func ruby(furigana: Bool, jyutping: Bool, pinyin: Bool) -> RubyKind? {
        if language == "ja" && furigana { return .furigana }
        if isCantonese && jyutping { return .jyutping }
        if language == "zh" && !isCantonese && pinyin { return .pinyin }
        return nil
    }

    /// The pinyin switch on a Chinese song. Turning it on for a song marked Cantonese says the
    /// song is sung in Mandarin, so the mark goes (as switching 粤拼 off does).
    func setPinyin(_ on: Bool) {
        if on && isCantonese { setCantonese(false) }
        UserDefaults.standard.set(on, forKey: PrefKey.showPinyin)
        revision += 1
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
        return lyrics.lines[..<min(index, lyrics.lines.count)].lastIndex { $0.enabled && !$0.content.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}
