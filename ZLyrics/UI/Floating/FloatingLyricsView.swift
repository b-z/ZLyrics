// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Desktop lyrics. At rest: only text. On hover: a glass plate with controls (prototype 01/02).
struct FloatingLyricsView: View {
    @EnvironmentObject var model: AppModel
    let drag: PanelDrag
    @ObservedObject var hover: PanelHover

    @AppStorage(PrefKey.style) private var styleRaw = LyricsStyle.bilingual.rawValue
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true
    @AppStorage(PrefKey.showFurigana) private var showFurigana = true
    @AppStorage(PrefKey.showRomaji) private var showRomaji = false
    @AppStorage(PrefKey.showKoreanRomaji) private var showKoreanRomaji = false
    /// Japanese and Korean romanisation are separate switches: some people want only one.
    private var romajiOn: Binding<Bool> { model.language == "ko" ? $showKoreanRomaji : $showRomaji }
    @AppStorage(PrefKey.showJyutping) private var showJyutping = true
    @AppStorage(PrefKey.showPinyin) private var showPinyin = false
    @AppStorage(PrefKey.locked) private var locked = false
    @AppStorage(PrefKey.fontSize) private var fontSize = 34.0
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.textStyle) private var textStyleRaw = DesktopTextStyle.accentEdge.rawValue
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true

    @State private var hovering = false
    @State private var hideTask: Task<Void, Never>?

    private var style: LyricsStyle { LyricsStyle(rawValue: styleRaw) ?? .bilingual }
    private var accent: Color { model.accent(accentHex, auto: autoAccent) }
    private var textStyle: DesktopTextStyle { DesktopTextStyle(rawValue: textStyleRaw) ?? .accentEdge }
    private var expanded: Bool { hovering && !locked }

    var body: some View {
        // The controls always take their space (invisible at rest), so the lyrics stay exactly
        // where they are when the plate appears around them.
        VStack(spacing: 0) {
            // Song and singer above the bar; an overlay, so a long title is cut short instead of
            // widening the panel.
            progressBar.padding(.top, 24)
                .overlay(alignment: .top) { trackLine }
                .padding(.bottom, 10)
                .opacity(expanded ? 1 : 0)
                .allowsHitTesting(expanded)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.player.clock.isPlaying)) { context in
                lyricsBlock(position: model.position(at: context.date))
                    .desktopTextStyle(textStyle, accent: accent, plate: !expanded)
            }
            .padding(.horizontal, textStyle.hasPlate ? 0 : 14)
            .padding(.vertical, textStyle.hasPlate ? 0 : 6)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { drag.lyricsMoved($0) }
            VStack(spacing: 0) {
                if style == .bilingual { nextLine.padding(.top, 4) }
                controls.padding(.top, 12)
            }
            .opacity(expanded ? 1 : 0)
            .allowsHitTesting(expanded)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(red: 0.11, green: 0.125, blue: 0.16).opacity(0.82))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.12)))
                .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                .opacity(expanded ? 1 : 0)
        }
        .padding(30) // room for the shadow
        .fixedSize()
        .contentShape(Rectangle().inset(by: 30))
        .gesture(DragGesture(minimumDistance: 3)
            .onChanged { _ in drag.changed() }
            .onEnded { _ in drag.ended() })
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { drag.resized($0) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .onChange(of: hover.inside) { _, inside in
            hideTask?.cancel()
            if inside {
                withAnimation(.easeOut(duration: 0.15)) { hovering = true }
            } else {
                hideTask = Task {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeIn(duration: 0.25)) { hovering = false }
                }
            }
        }
    }

    // MARK: Lyrics

    @ViewBuilder
    private func lyricsBlock(position: TimeInterval) -> some View {
        if let lyrics = model.lyrics, let index = lyrics.lineIndex(at: position),
           !lyrics.lines[index].content.trimmingCharacters(in: .whitespaces).isEmpty {
            let sung = lyrics.sungCharacters(line: index, at: position)
            let translation = showTranslation ? model.translation(of: index) : nil
            switch style {
            case .simple:
                main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: false, jyutping: showJyutping, pinyin: showPinyin))
            case .bilingual:
                VStack(spacing: 8) {
                    main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: false, jyutping: showJyutping, pinyin: showPinyin))
                    if let translation { sub(translation) }
                }
            case .learn:
                VStack(spacing: 6) {
                    main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping, pinyin: showPinyin))
                    if romajiOn.wrappedValue, model.language == "ja" || model.language == "ko", let r = model.romaji(of: index) {
                        Text(r).font(.system(size: fontSize * 0.42)).foregroundStyle(.white.opacity(0.75))
                    }
                    if let translation { sub(translation) }
                }
            case .scroll:
                VStack(alignment: .leading, spacing: 8) {
                    if let p = model.previousIndex(before: index) { side(lyrics.lines[p].content) }
                    main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: false, jyutping: showJyutping, pinyin: showPinyin))
                    if let translation { sub(translation) }
                    if let n = model.nextIndex(after: index) { side(lyrics.lines[n].content) }
                }
            }
        } else if let track = model.track {
            Text(statusText(track))
                .font(.system(size: max(15, fontSize * 0.5), weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                
        }
    }

    /// "下一句 · …" under the lyrics on the plate (bilingual style).
    private var nextLine: some View {
        let text = model.lyrics.flatMap { l in model.nextIndex(after: model.currentIndex).map { l.lines[$0].content } }
        return Text(text.map { String(localized: "下一句 · \($0)") } ?? " ")
            .font(.system(size: 14))
            .foregroundStyle(.white.opacity(0.62))
            .lineLimit(1)
            .textLocale(model.textLocale)
    }

    private func statusText(_ track: NowPlayingTrack) -> String {
        switch model.lyricsState {
        case .searching: return String(localized: "♪ \(track.title) · 正在找歌词")
        case .notFound: return String(localized: "♪ \(track.title) · 没找到可靠的歌词")
        default: return "♪ \(track.title)\(track.artist.isEmpty ? "" : " · \(track.artist)")"
        }
    }

    private func main(_ line: LyricsLine, sung: Double, ruby: RubyKind?) -> some View {
        LyricLineText(line: line, sung: sung, size: fontSize, accent: accent, ruby: ruby)
            .textLocale(model.textLocale)
            
    }

    private func sub(_ text: String) -> some View {
        Text(text)
            .lyricFont(size: fontSize * 0.52)
            .foregroundStyle(.white.opacity(0.95))
            .textLocale(LyricsLanguage.translationLocale)
            
    }

    private func side(_ text: String) -> some View {
        Text(text)
            .lyricFont(size: fontSize * 0.6)
            .textLocale(model.textLocale)
            .foregroundStyle(.white.opacity(0.7))
            
    }

    // MARK: Hover chrome

    private var trackLine: some View {
        let title = model.track?.title ?? ""
        let artist = model.track?.artist ?? ""
        return Text(artist.isEmpty ? title : "\(title) · \(artist)")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.78))
            .lineLimit(1)
            .truncationMode(.middle)
            .help(artist.isEmpty ? title : "\(title) · \(artist)")
    }

    private var progressBar: some View {
        // The bar's own drag wins over the panel's (child gestures take precedence).
        SeekBar(tint: accent, height: 3, showTimes: false)
    }

    private var controls: some View {
        HStack(spacing: 18) {
            HStack(spacing: 2) {
                IconButton(symbol: "backward.fill", label: String(localized: "上一首")) { model.player.previous() }
                IconButton(symbol: model.player.clock.isPlaying ? "pause.fill" : "play.fill", label: String(localized: "播放/暂停"), size: 18, filled: true) { model.player.playPause() }
                IconButton(symbol: "forward.fill", label: String(localized: "下一首")) { model.player.next() }
            }
            HStack(spacing: 0) {
                Button { model.setOffset(model.offset - 0.1) } label: { Image(systemName: "minus").frame(width: 30, height: 30).contentShape(Rectangle()) }
                    .buttonStyle(.plain).handCursor().help("歌词延后 0.1 秒").accessibilityLabel("歌词延后 0.1 秒")
                Text("对时 \(formatOffset(model.offset))")
                    .font(.system(size: 12).monospacedDigit())
                    .frame(minWidth: 76)
                Button { model.setOffset(model.offset + 0.1) } label: { Image(systemName: "plus").frame(width: 30, height: 30).contentShape(Rectangle()) }
                    .buttonStyle(.plain).handCursor().help("歌词提前 0.1 秒").accessibilityLabel("歌词提前 0.1 秒")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .disabled(model.lyrics == nil)

            HStack(spacing: 6) {
                if model.canTranslate && (model.hasTranslation || model.translationState != .idle) {
                    PillButton(title: translationTitle, active: showTranslation, accent: accent) {
                        if showTranslation || model.translation(of: model.currentIndex ?? 0) != nil || !model.needsTranslation {
                            showTranslation.toggle()
                        } else {
                            showTranslation = true
                            model.translate(force: false)
                        }
                    }
                }
                if model.language == "zh" {
                    PillButton(title: String(localized: "拼音"), active: !model.isCantonese && showPinyin, accent: accent) {
                        model.setPinyin(!(!model.isCantonese && showPinyin))
                    }
                    PillButton(title: String(localized: "粤拼"), active: model.isCantonese && showJyutping, accent: accent) {
                        if model.isCantonese && showJyutping { model.setCantonese(false) } else { showJyutping = true; model.setCantonese(true) }
                    }
                }
                PillButton(title: model.candidates.isEmpty ? String(localized: "歌词搜索") : String(localized: "歌词搜索 · \(model.candidates.count)")) {
                    WindowManager.shared.showFixLyrics()
                }
                IconButton(symbol: "macwindow", label: String(localized: "打开歌词页（大窗口）")) { WindowManager.shared.showLyrics() }
                IconButton(symbol: "lock", label: String(localized: "锁定：鼠标穿透歌词，在菜单栏解锁")) { locked = true; hovering = false }
                Menu {
                    Picker("显示风格", selection: $styleRaw) {
                        ForEach(LyricsStyle.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Divider()
                    Button("打开歌词页") { WindowManager.shared.showLyrics() }
                    if let track = model.track, SourceLauncher.canOpen(track) {
                        Button("回到 \(track.appName)") { SourceLauncher.open(track) }
                    }
                    Button("关于这首歌…") { WindowManager.shared.showSongAbout() }
                    Button("重新翻译") { model.translate(force: true) }
                    Button("管理译文…") { WindowManager.shared.showTranslations() }
                    Button("歌词对时…") { WindowManager.shared.showTiming() }
                    Button("设置…") { WindowManager.shared.showSettings() }
                    Divider()
                    Button("退出 ZLyrics") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .medium)).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .handCursor()
                .foregroundStyle(.white)
                // AppKit draws a menu button's label as a template in the label colour, which is
                // near-black in light mode and vanishes on the dark plate: draw it as in dark mode.
                .environment(\.colorScheme, .dark)
                .accessibilityLabel("更多")
            }
        }
    }

    private var translationTitle: String {
        switch model.translationState {
        case .running: return String(localized: "翻译中…")
        case .failed: return String(localized: "译文 ⚠︎")
        case .idle: return String(localized: "译文")
        }
    }
}
