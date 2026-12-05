// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Prototype 04: the lyrics page. Colours follow the artwork; the current line is large.
struct LyricsWindowView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true
    @AppStorage(PrefKey.showFurigana) private var showFurigana = true
    @AppStorage(PrefKey.showRomaji) private var showRomaji = false
    @AppStorage(PrefKey.showKoreanRomaji) private var showKoreanRomaji = false
    /// Japanese and Korean romanisation are separate switches: some people want only one.
    private var romajiOn: Binding<Bool> { model.language == "ko" ? $showKoreanRomaji : $showRomaji }
    @AppStorage(PrefKey.showJyutping) private var showJyutping = true
    @AppStorage(PrefKey.showPinyin) private var showPinyin = false
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @AppStorage(PrefKey.lyricsOnTop) private var onTop = false
    @AppStorage(PrefKey.lyricsAboutOpen) private var aboutOpen = false

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    @State private var userScrolledAt: Date?
    @State private var tint = Color(red: 0.35, green: 0.24, blue: 0.45)

    var body: some View {
        HStack(spacing: 0) {
            songColumn
                .frame(width: 340)
            lyricsColumn
            if aboutOpen && model.track != nil {
                SongAboutPanel(accent: accent) { withAnimation(.easeOut(duration: 0.2)) { aboutOpen = false } }
                    .frame(width: 320)
                    .padding(.top, 28)   // below the title bar
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(minWidth: 880, minHeight: 560)
        // The pin sits alone in the window's top-right corner, level with the traffic lights.
        .overlay(alignment: .topTrailing) {
            IconButton(symbol: onTop ? "pin.fill" : "pin", label: onTop ? String(localized: "取消固定在最前") : String(localized: "固定在最前"), size: 13, filled: onTop) {
                onTop.toggle()
                WindowManager.shared.applyLyricsOnTop()
            }
            .padding(.top, 4)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .ignoresSafeArea()
        }
        .background {
            ZStack {
                Color(red: 0.09, green: 0.075, blue: 0.06)
                RadialGradient(colors: [tint.opacity(0.9), .clear], center: UnitPoint(x: 0.2, y: 0.3), startRadius: 0, endRadius: 800)
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        // A new song without an introduction closes the sidebar; one already written keeps it open.
        .onChange(of: model.track?.id) { _, _ in
            SongAboutModel.shared.refresh()
            if aboutOpen, SongAboutModel.shared.state == .empty { withAnimation(.easeOut(duration: 0.2)) { aboutOpen = false } }
        }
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
                Text(model.track == nil ? String(localized: "没有在播放") : model.displayTitle).font(.system(size: 22, weight: .bold)).lineLimit(2)
                Text(model.track?.artist ?? "").font(.system(size: 15)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                if let track = model.track, SourceLauncher.canOpen(track) {
                    LinkButton(title: String(localized: "回到 \(track.appName)"), symbol: "arrow.up.forward.app") { SourceLauncher.open(track) }
                        .padding(.top, 4)
                    .help("切到正在放这首歌的 app；浏览器会切到对应的标签页")
                }
            }

            SeekBar()
            .frame(width: 260)

            HStack(spacing: 10) {
                IconButton(symbol: "backward.fill", label: String(localized: "上一首"), size: 18) { model.player.previous() }
                Button { model.player.playPause() } label: {
                    Image(systemName: model.player.clock.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 48, height: 48)
                        .background(.white, in: Circle())
                }
                .buttonStyle(.plain)
                .handCursor()
                .accessibilityLabel("播放/暂停")
                IconButton(symbol: "forward.fill", label: String(localized: "下一首"), size: 18) { model.player.next() }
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
            // Two kinds of controls, kept apart: what the lyrics show (switches, grouped like a
            // segmented control) and the windows that change them (plain tool buttons).
            HStack(spacing: 16) {
                if model.lyrics != nil, !displaySwitches.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(displaySwitches, id: \.title) { sw in
                            SwitchChip(title: sw.title, on: sw.on, accent: accent, action: sw.toggle).help(sw.help)
                        }
                    }
                    .padding(3)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                HStack(spacing: 4) {
                    if model.canTranslate { translationTool }
                    ToolButton(symbol: "magnifyingglass", title: String(localized: "歌词搜索")) { WindowManager.shared.showFixLyrics() }
                        .help("换一份歌词，或者手动搜")
                    if !aboutOpen && model.track != nil {
                        ToolButton(symbol: "info.circle", title: String(localized: "关于这首歌")) {
                            withAnimation(.easeOut(duration: 0.2)) { aboutOpen = true }
                        }
                        .help("在右边展开这首歌的简介")
                    }
                }
            }
            .padding(.top, 16)
            .padding(.trailing, 28)
        }
    }

    private struct DisplaySwitch {
        let title: String
        let on: Bool
        var help = ""
        let toggle: () -> Void
    }

    /// What can be shown with this song's lyrics.
    private var displaySwitches: [DisplaySwitch] {
        var r: [DisplaySwitch] = []
        if model.canTranslate {
            r.append(DisplaySwitch(title: String(localized: "译文"), on: showTranslation && model.hasTranslation, help: String(localized: "显示译文（\(TranslationTarget.name)）")) {
                showTranslation.toggle()
                if showTranslation { model.translateIfNeeded() }
            })
        }
        if model.language == "ja" {
            r.append(DisplaySwitch(title: String(localized: "注音"), on: showFurigana, help: String(localized: "汉字上方标假名")) { showFurigana.toggle() })
        }
        if model.language == "ja" || model.language == "ko" {
            r.append(DisplaySwitch(title: String(localized: "罗马音"), on: romajiOn.wrappedValue) {
                romajiOn.wrappedValue.toggle()
            })
        }
        if model.language == "zh" {
            r.append(DisplaySwitch(title: String(localized: "拼音"), on: !model.isCantonese && showPinyin,
                                   help: String(localized: "普通话：每个字上面显示拼音")) {
                model.setPinyin(!(!model.isCantonese && showPinyin))
            })
            r.append(DisplaySwitch(title: String(localized: "粤拼"), on: model.isCantonese && showJyutping,
                                   help: String(localized: "粤语歌：每个字上面显示粤拼。同一歌手的其他歌会自动打开。")) {
                if model.isCantonese && showJyutping { model.setCantonese(false) } else { showJyutping = true; model.setCantonese(true) }
            })
        }
        return r
    }

    /// While translating: the status. Without any translation: one click to translate.
    /// Otherwise the way into all kept versions.
    @ViewBuilder
    private var translationTool: some View {
        switch model.translationState {
        case .running(let name):
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(.white)
                Text("AI 正在翻译…").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(accent)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            .help("\(name)翻译中。点这里打开「管理译文」，可以取消。")
            .onTapGesture { WindowManager.shared.showTranslations() }
        case .failed(let message) where !model.hasTranslation:
            ToolButton(symbol: "exclamationmark.triangle", title: String(localized: "翻译失败 · 重试")) { model.translate(force: true) }
                .help(message)
        default:
            if !model.hasTranslation {
                ToolButton(symbol: "sparkles", title: String(localized: "AI 翻译"), tint: accent) {
                    showTranslation = true
                    model.translate(force: true)
                }
                .help("把这首歌翻译成\(TranslationTarget.name)；也可以在「管理译文」里用 ChatGPT 等自己翻译")
            } else {
                ToolButton(symbol: "character.bubble", title: String(localized: "管理译文")) { WindowManager.shared.showTranslations() }
                    .help("重新翻译、换回旧版本、逐句修改、贴入 ChatGPT 的翻译")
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
                // Fade the list out under the toolbar and at the bottom edge.
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                             .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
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
                // The sidebar changes the column's width and so every row's height: re-centre.
                .onChange(of: aboutOpen) { _, _ in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        if let i = model.currentIndex { withAnimation(LyricsMotion.change) { proxy.scrollTo(i, anchor: UnitPoint(x: 0, y: 0.35)) } }
                    }
                }
            }
            .id(model.revision)
        } else {
            VStack(spacing: 12) {
                Text(emptyText).font(.system(size: 18, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                if model.lyricsState == .notFound || model.lyricsState == .disabled {
                    PillButton(title: String(localized: "歌词搜索")) { WindowManager.shared.showFixLyrics() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyText: String {
        switch model.lyricsState {
        case .idle: return String(localized: "放一首歌，歌词会出现在这里")
        case .searching: return String(localized: "正在找歌词…")
        case .notFound: return String(localized: "没找到可靠的歌词")
        case .disabled: return String(localized: "这首歌设为不显示歌词")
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
                       ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping, pinyin: showPinyin),
                       romaji: romajiOn.wrappedValue && (model.language == "ja" || model.language == "ko") ? model.romaji(of: index) : nil,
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
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
            .accessibilityHint("跳到这一句")
            .accessibilityAction { model.player.seek(to: line.position - model.offset) }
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
                Text(translation).lyricFont(size: 20)
                    .foregroundStyle(.white.opacity(isCurrent ? 1 : 0.9))
                    .textLocale(LyricsLanguage.translationLocale)
            }
        }
        // Narrower than the column, so the current (full-size) line has room to wrap the same way.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lineText(sung: Double?) -> some View {
        LyricLineText(line: line, sung: sung, size: 34, weight: .bold, accent: accent,
                      base: isCurrent ? .white : .white.opacity(0.85), ruby: ruby)
            .textLocale(model.textLocale)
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

/// One switch in the display group: lit in the accent colour when on.
private struct SwitchChip: View {
    let title: String
    let on: Bool
    let accent: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: on ? .semibold : .medium))
                .foregroundStyle(on ? accent : .white.opacity(hovering ? 0.95 : 0.6))
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(on ? accent.opacity(0.2) : (hovering ? Color.white.opacity(0.06) : .clear),
                            in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .handCursor()
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A button that opens a tool window: icon and label, no fill until the mouse is over it.
private struct ToolButton: View {
    let symbol: String
    let title: String
    var tint: Color = .white
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(tint.opacity(hovering ? 1 : 0.85))
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(.white.opacity(hovering ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .handCursor()
    }
}
