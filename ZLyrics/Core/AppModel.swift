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
            let info = searchInfo(title: current.title, artist: current.artist)
            let results = await LyricsSearch.search(info, duration: current.duration)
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
        lyricsState = .loaded
        romajiCache = [:]
        revision += 1
        if save { LyricsStore.save(new, for: track) }
        if Prefs.autoTranslate { translateIfNeeded() }
    }

    /// Looks for candidates again (the fix-lyrics window).
    func searchCandidates() {
        guard let track, !searchingCandidates else { return }
        searchingCandidates = true
        Task {
            let results = await LyricsSearch.search(searchInfo(title: track.title, artist: track.artist), duration: track.duration)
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

    /// Runs the AI model, then the on-device translator if AI is off or fails.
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
        var engines: [LyricsTranslator] = []
        if Prefs.useAI, Prefs.aiProvider.apiKey != nil { engines.append(AITranslator(provider: Prefs.aiProvider)) }
        if Prefs.useAppleTranslation { engines.append(AppleTranslator()) }
        guard !engines.isEmpty else {
            translationState = .failed("没有可用的翻译方式。到「设置 › 翻译」里打开一种。")
            return
        }
        let lang = language
        translateTask = Task { [weak self] in
            var lastError = ""
            for engine in engines {
                guard let self, !Task.isCancelled else { return }
                self.translationState = .running(engine.name)
                do {
                    let result = try await engine.translate(title: track.title, artist: track.artist, lines: texts, sourceLanguage: lang)
                    guard !Task.isCancelled, self.lyrics === lyrics else { return }
                    self.apply(result, to: indices, of: lyrics, track: track)
                    self.translationState = .idle
                    return
                } catch {
                    lastError = "\(engine.name)：" + ((error as? TranslationFailure)?.message ?? error.localizedDescription)
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.translationState = .failed(lastError)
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

    func romaji(of index: Int) -> String? {
        guard language == "ja", let lyrics, lyrics.lines.indices.contains(index) else { return nil }
        if let cached = romajiCache[index] { return cached }
        let r = Reading.romaji(lyrics.lines[index].content)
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
