// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Prototype 04: the lyrics page. Colours follow the artwork; the current line is large.
struct LyricsWindowView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true
    @AppStorage(PrefKey.showFurigana) private var showFurigana = true
    @AppStorage(PrefKey.showRomaji) private var showRomaji = false
    @AppStorage(PrefKey.showJyutping) private var showJyutping = true
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @AppStorage(PrefKey.lyricsOnTop) private var onTop = false

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    @State private var userScrolledAt: Date?
    @State private var tint = Color(red: 0.35, green: 0.24, blue: 0.45)

    var body: some View {
        HStack(spacing: 0) {
            songColumn
                .frame(width: 340)
            lyricsColumn
        }
        .frame(minWidth: 880, minHeight: 560)
        .background {
            ZStack {
                Color(red: 0.09, green: 0.075, blue: 0.06)
                RadialGradient(colors: [tint.opacity(0.9), .clear], center: UnitPoint(x: 0.2, y: 0.3), startRadius: 0, endRadius: 800)
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.artwork, initial: true) { _, art in tint = art.flatMap(averageColor) ?? Color(red: 0.35, green: 0.24, blue: 0.45) }
    }

    // MARK: Left

    private var songColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            Group {
                if let art = model.artwork {
                    Image(nsImage: art).resizable().aspectRatio(1, contentMode: .fill)
                } else {
                    ZStack { Color.white.opacity(0.08); Image(systemName: "music.note").font(.system(size: 54)).foregroundStyle(.white.opacity(0.5)) }
                }
            }
            .frame(width: 260, height: 260)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.45), radius: 30, y: 16)

            VStack(alignment: .leading, spacing: 4) {
                Text(model.track == nil ? "没有在播放" : model.displayTitle).font(.system(size: 22, weight: .bold)).lineLimit(2)
                Text(model.track?.artist ?? "").font(.system(size: 15)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                if let track = model.track, SourceLauncher.canOpen(track) {
                    Button { SourceLauncher.open(track) } label: {
                        Label("回到 \(track.appName)", systemImage: "arrow.up.forward.app")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                    .help("切到正在放这首歌的 app；浏览器会切到对应的标签页")
                }
            }

            SeekBar()
            .frame(width: 260)

            HStack(spacing: 10) {
                IconButton(symbol: "backward.fill", label: "上一首", size: 18) { model.player.previous() }
                Button { model.player.playPause() } label: {
                    Image(systemName: model.player.clock.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 48, height: 48)
                        .background(.white, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("播放/暂停")
                IconButton(symbol: "forward.fill", label: "下一首", size: 18) { model.player.next() }
            }
            .frame(width: 260) // centred under the artwork and progress bar
            Spacer()
        }
        .padding(.top, 56)
        .padding(.leading, 48)
    }

    // MARK: Right

    private var lyricsColumn: some View {
        ZStack(alignment: .topTrailing) {
            lyricsList
            HStack(spacing: 6) {
                // Without lyrics only the search makes sense.
                if model.lyrics != nil {
                if model.language != "zh" {
                    PillButton(title: "译文", active: showTranslation, accent: accent) {
                        showTranslation.toggle()
                        if showTranslation { model.translateIfNeeded() }
                    }
                }
                if model.language == "ja" {
                    PillButton(title: "注音", active: showFurigana, accent: accent) { showFurigana.toggle() }
                }
                if model.language == "ja" || model.language == "ko" {
                    PillButton(title: "罗马音", active: showRomaji, accent: accent) { showRomaji.toggle() }
                        .help(model.language == "ko" ? "按实际发音标注（连音、鼻音化等），如 십육 → simnyuk" : "")
                }
                if model.language == "zh" {
                    PillButton(title: "粤拼", active: model.isCantonese && showJyutping, accent: accent) {
                        if model.isCantonese && showJyutping { model.setCantonese(false) } else { showJyutping = true; model.setCantonese(true) }
                    }
                    .help("这首是粤语歌：每个字上面显示粤拼。同一歌手的其他歌会自动打开。")
                }
                if model.language != "zh" { translationButton }
                }
                PillButton(title: "歌词搜索") { WindowManager.shared.showFixLyrics() }
                IconButton(symbol: onTop ? "pin.fill" : "pin", label: onTop ? "取消固定在最前" : "固定在最前", size: 14, filled: onTop) {
                    onTop.toggle()
                    WindowManager.shared.applyLyricsOnTop()
                }
            }
            .padding(.top, 16)
            .padding(.trailing, 24)
        }
    }

    /// While translating: what is running. Without any translation: one click to translate.
    /// Otherwise the way into all kept versions.
    @ViewBuilder
    private var translationButton: some View {
        switch model.translationState {
        case .running(let name):
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(.white)
                Text("AI 正在翻译…").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 8))
            .help("\(name)翻译中。点开「管理译文」可以取消。")
            .onTapGesture { WindowManager.shared.showTranslations() }
        case .failed(let message) where !model.hasTranslation:
            PillButton(title: "翻译失败 · 重试") { model.translate(force: true) }
                .help(message)
        default:
            if !model.hasTranslation {
                PillButton(title: "AI 翻译", active: true, accent: accent) {
                    showTranslation = true
                    model.translate(force: true)
                }
                .help("把这首歌翻译成中文；之后可以在「管理译文」里换引擎或改字")
            } else {
                PillButton(title: "管理译文") { WindowManager.shared.showTranslations() }
                    .help("重新翻译、换回旧版本译文、逐句修改")
            }
        }
    }

    @ViewBuilder
    private var lyricsList: some View {
        if let lyrics = model.lyrics {
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: the scroll position must be exact to centre the current line.
                    VStack(alignment: .leading, spacing: 10) {
                        Color.clear.frame(height: 140)
                        ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                            if line.enabled && !line.content.trimmingCharacters(in: .whitespaces).isEmpty {
                                row(lyrics: lyrics, index: index, line: line).id(index)
                            }
                        }
                        Color.clear.frame(height: 320)
                    }
                    .padding(.horizontal, 24)
                    .padding(.trailing, 48)
                }
                .scrollIndicators(.never)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting || phase == .decelerating { userScrolledAt = Date() }
                }
                .onChange(of: model.currentIndex) { _, index in
                    guard let index else { return }
                    if let t = userScrolledAt, Date().timeIntervalSince(t) < 3 { return }
                    withAnimation(LyricsMotion.change) { proxy.scrollTo(index, anchor: UnitPoint(x: 0, y: 0.35)) }
                }
                // A jump in the song (seek bar, double-clicked line) always brings the lines along,
                // even right after the user scrolled the list by hand.
                .onReceive(model.player.$seekCount.dropFirst()) { _ in
                    userScrolledAt = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        guard let lyrics = model.lyrics else { return }
                        let index = lyrics.lineIndex(at: model.position()) ?? 0
                        withAnimation(LyricsMotion.change) { proxy.scrollTo(index, anchor: UnitPoint(x: 0, y: 0.35)) }
                    }
                }
                .onAppear {
                    if let i = model.currentIndex { proxy.scrollTo(i, anchor: UnitPoint(x: 0, y: 0.35)) }
                }
            }
            .id(model.revision)
        } else {
            VStack(spacing: 12) {
                Text(emptyText).font(.system(size: 18, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                if model.lyricsState == .notFound || model.lyricsState == .disabled {
                    PillButton(title: "歌词搜索") { WindowManager.shared.showFixLyrics() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyText: String {
        switch model.lyricsState {
        case .idle: return "放一首歌，歌词会出现在这里"
        case .searching: return "正在找歌词…"
        case .notFound: return "没找到可靠的歌词"
        case .disabled: return "这首歌设为不显示歌词"
        case .loaded: return ""
        }
    }

    private func row(lyrics: Lyrics, index: Int, line: LyricsLine) -> some View {
        let isCurrent = model.currentIndex == index
        let distance = abs(index - (model.currentIndex ?? index))
        return WindowLyricRow(model: model, lyrics: lyrics, index: index, line: line,
                       isCurrent: isCurrent,
                       playing: isCurrent && model.player.clock.isPlaying,
                       dim: max(0.3, 0.62 - Double(min(distance, 6)) * 0.06),
                       accent: accent,
                       ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping),
                       romaji: showRomaji && (model.language == "ja" || model.language == "ko") ? model.romaji(of: index) : nil,
                       translation: showTranslation ? model.translation(of: index) : nil)
            .equatable()
    }
}

/// One line on the lyrics page. Every row keeps the same layout whether current or not; the
/// change is only a scale and an opacity (both cheap to animate), so moving to the next line never
/// re-flows the list. Equatable and not observing the model: a tick of the player redraws only the
/// current row (through its TimelineView), not the whole page.
private struct WindowLyricRow: View, Equatable {
    let model: AppModel
    let lyrics: Lyrics
    let index: Int
    let line: LyricsLine
    let isCurrent: Bool
    let playing: Bool
    let dim: Double
    let accent: Color
    let ruby: RubyKind?
    let romaji: String?
    let translation: String?

    static let restScale: CGFloat = 0.8

    static func == (a: Self, b: Self) -> Bool {
        a.lyrics === b.lyrics && a.index == b.index && a.isCurrent == b.isCurrent && a.playing == b.playing
            && a.dim == b.dim && a.accent == b.accent && a.ruby == b.ruby && a.romaji == b.romaji
            && a.translation == b.translation && a.line.content == b.line.content
    }

    var body: some View {
        content
            .scaleEffect(isCurrent ? 1 : Self.restScale, anchor: .leading)
            .opacity(isCurrent ? 1 : dim)
            .animation(LyricsMotion.change, value: isCurrent)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.player.seek(to: line.position - model.offset) }
            .help("双击跳到这一句")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isCurrent {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { context in
                    lineText(sung: lyrics.sungCharacters(line: index, at: model.position(at: context.date)))
                }
            } else {
                lineText(sung: nil)
            }
            if let romaji {
                Text(romaji).font(.system(size: 15)).foregroundStyle(isCurrent ? accent.opacity(0.85) : .white.opacity(0.7))
            }
            if let translation {
                Text(translation).font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white.opacity(isCurrent ? 1 : 0.9))
            }
        }
        // Narrower than the column, so the current (full-size) line has room to wrap the same way.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lineText(sung: Double?) -> some View {
        LyricLineText(line: line, sung: sung, size: 34, weight: .bold, accent: accent,
                      base: isCurrent ? .white : .white.opacity(0.85), ruby: ruby)
    }
}

/// One curve for the line change: rows rescaling and the list scrolling move together.
private enum LyricsMotion {
    static let change = Animation.easeInOut(duration: 0.45)
}

/// Average colour of an image, darkened a bit, for the page background.
private func averageColor(_ image: NSImage) -> Color? {
    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    var pixel = [UInt8](repeating: 0, count: 4)
    guard let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.interpolationQuality = .medium
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return Color(red: Double(pixel[0]) / 255 * 0.75, green: Double(pixel[1]) / 255 * 0.75, blue: Double(pixel[2]) / 255 * 0.75)
}
