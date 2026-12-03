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
    @AppStorage(PrefKey.showJyutping) private var showJyutping = true
    @AppStorage(PrefKey.locked) private var locked = false
    @AppStorage(PrefKey.fontSize) private var fontSize = 34.0
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"

    @State private var hovering = false
    @State private var hideTask: Task<Void, Never>?

    private var style: LyricsStyle { LyricsStyle(rawValue: styleRaw) ?? .bilingual }
    private var accent: Color { Color(hex: accentHex) }
    private var expanded: Bool { hovering && !locked }

    var body: some View {
        VStack(spacing: 0) {
            if expanded { progressBar.padding(.bottom, 10) }
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.player.clock.isPlaying)) { context in
                lyricsBlock(position: model.position(at: context.date))
            }
            if expanded { controls.padding(.top, 14) }
        }
        .padding(.horizontal, expanded ? 28 : 16)
        .padding(.vertical, expanded ? 16 : 8)
        .background {
            if expanded {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color(red: 0.11, green: 0.125, blue: 0.16).opacity(0.82))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.12)))
                    .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
            }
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
                main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: false, jyutping: showJyutping))
            case .bilingual:
                VStack(spacing: 8) {
                    main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: false, jyutping: showJyutping))
                    if let translation { sub(translation) }
                    if expanded, let n = model.nextIndex(after: index) {
                        Text("下一句 · \(lyrics.lines[n].content)")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.62))
                            .padding(.top, 2)
                    }
                }
            case .learn:
                VStack(spacing: 6) {
                    main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping))
                    if showRomaji, model.language == "ja", let r = model.romaji(of: index) {
                        Text(r).font(.system(size: fontSize * 0.42)).foregroundStyle(.white.opacity(0.75)).shadowed()
                    }
                    if let translation { sub(translation) }
                }
            case .scroll:
                VStack(alignment: .leading, spacing: 8) {
                    if let p = model.previousIndex(before: index) { side(lyrics.lines[p].content) }
                    main(lyrics.lines[index], sung: sung, ruby: model.ruby(furigana: false, jyutping: showJyutping))
                    if let translation { sub(translation) }
                    if let n = model.nextIndex(after: index) { side(lyrics.lines[n].content) }
                }
            }
        } else if let track = model.track {
            Text(statusText(track))
                .font(.system(size: max(15, fontSize * 0.5), weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .shadowed()
        }
    }

    private func statusText(_ track: NowPlayingTrack) -> String {
        switch model.lyricsState {
        case .searching: return "♪ \(track.title) · 正在找歌词"
        case .notFound: return "♪ \(track.title) · 没找到可靠的歌词"
        default: return "♪ \(track.title)\(track.artist.isEmpty ? "" : " · \(track.artist)")"
        }
    }

    private func main(_ line: LyricsLine, sung: Double, ruby: RubyKind?) -> some View {
        LyricLineText(line: line, sung: sung, size: fontSize, accent: accent, ruby: ruby)
            .shadowed()
    }

    private func sub(_ text: String) -> some View {
        Text(text)
            .font(.system(size: fontSize * 0.52))
            .foregroundStyle(.white.opacity(0.88))
            .shadowed()
    }

    private func side(_ text: String) -> some View {
        Text(text)
            .font(.system(size: fontSize * 0.6))
            .foregroundStyle(.white.opacity(0.55))
            .shadowed()
    }

    // MARK: Hover chrome

    private var progressBar: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let duration = model.track?.duration ?? 0
            let fraction = duration > 0 ? min(1, model.player.clock.position(at: context.date) / duration) : 0
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule().fill(accent).frame(width: geo.size.width * fraction)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    if duration > 0 { model.player.seek(to: Double(location.x / geo.size.width) * duration) }
                }
            }
            .frame(height: 3)
        }
    }

    private var controls: some View {
        HStack(spacing: 18) {
            HStack(spacing: 2) {
                IconButton(symbol: "backward.fill", label: "上一首") { model.player.previous() }
                IconButton(symbol: model.player.clock.isPlaying ? "pause.fill" : "play.fill", label: "播放/暂停", size: 18, filled: true) { model.player.playPause() }
                IconButton(symbol: "forward.fill", label: "下一首") { model.player.next() }
            }
            HStack(spacing: 0) {
                Button { model.setOffset(model.offset - 0.1) } label: { Image(systemName: "minus").frame(width: 30, height: 30).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("歌词延后 0.1 秒").accessibilityLabel("歌词延后 0.1 秒")
                Text("对时 \(formatOffset(model.offset))")
                    .font(.system(size: 12).monospacedDigit())
                    .frame(minWidth: 76)
                Button { model.setOffset(model.offset + 0.1) } label: { Image(systemName: "plus").frame(width: 30, height: 30).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("歌词提前 0.1 秒").accessibilityLabel("歌词提前 0.1 秒")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .disabled(model.lyrics == nil)

            HStack(spacing: 6) {
                PillButton(title: translationTitle, active: showTranslation, accent: accent) {
                    if showTranslation || model.translation(of: model.currentIndex ?? 0) != nil || !model.needsTranslation {
                        showTranslation.toggle()
                    } else {
                        showTranslation = true
                        model.translate(force: false)
                    }
                }
                if model.language == "zh" {
                    PillButton(title: "粤拼", active: model.isCantonese && showJyutping, accent: accent) {
                        if model.isCantonese && showJyutping { model.setCantonese(false) } else { showJyutping = true; model.setCantonese(true) }
                    }
                }
                PillButton(title: model.candidates.isEmpty ? "换一份" : "换一份 · \(model.candidates.count)") {
                    WindowManager.shared.showFixLyrics()
                }
                IconButton(symbol: "lock", label: "锁定：鼠标穿透歌词，在菜单栏解锁") { locked = true; hovering = false }
                Menu {
                    Picker("显示风格", selection: $styleRaw) {
                        ForEach(LyricsStyle.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Divider()
                    Button("打开歌词页") { WindowManager.shared.showLyrics() }
                    Button("AI 重新翻译") { model.translate(force: true) }
                    Button("设置…") { WindowManager.shared.showSettings() }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .medium)).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .foregroundStyle(.white)
                .accessibilityLabel("更多")
            }
        }
    }

    private var translationTitle: String {
        switch model.translationState {
        case .running: return "翻译中…"
        case .failed: return "译文 ⚠︎"
        case .idle: return "译文"
        }
    }
}

private extension View {
    func shadowed() -> some View {
        shadow(color: .black.opacity(0.55), radius: 7, y: 1)
    }
}
