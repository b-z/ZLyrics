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
                    PillButton(title: "罗马音", active: showRomaji, accent: accent) { showRomaji.toggle() }
                }
                if model.language == "zh" {
                    PillButton(title: "粤拼", active: model.isCantonese && showJyutping, accent: accent) {
                        if model.isCantonese && showJyutping { model.setCantonese(false) } else { showJyutping = true; model.setCantonese(true) }
                    }
                    .help("这首是粤语歌：每个字上面显示粤拼。同一歌手的其他歌会自动打开。")
                }
                if model.language != "zh" {
                    PillButton(title: "管理译文") { WindowManager.shared.showTranslations() }
                        .help("重新翻译、换回旧版本译文、逐句修改")
                }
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

    @ViewBuilder
    private var lyricsList: some View {
        if let lyrics = model.lyrics {
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: the scroll position must be exact to centre the current line.
                    VStack(alignment: .leading, spacing: 22) {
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
        WindowLyricRow(lyrics: lyrics, index: index, line: line,
                       isCurrent: model.currentIndex == index,
                       distance: abs(index - (model.currentIndex ?? index)),
                       accent: accent,
                       ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping),
                       romaji: showRomaji && model.language == "ja" ? model.romaji(of: index) : nil,
                       translation: showTranslation ? model.translation(of: index) : nil)
    }
}

/// One line on the lyrics page. Every line is laid out at the current line's size and the others
/// are drawn smaller, so moving to the next line animates (scale, colour) instead of re-flowing.
private struct WindowLyricRow: View {
    @EnvironmentObject var model: AppModel
    let lyrics: Lyrics
    let index: Int
    let line: LyricsLine
    let isCurrent: Bool
    let distance: Int
    let accent: Color
    let ruby: RubyKind?
    let romaji: String?
    let translation: String?

    private static let restScale: CGFloat = 0.72

    var body: some View {
        ScaledRow(scale: isCurrent ? 1 : Self.restScale) {
            content.scaleEffect(isCurrent ? 1 : Self.restScale, anchor: .topLeading)
        }
        .opacity(isCurrent ? 1 : max(0.3, 0.62 - Double(distance) * 0.06))
        .blur(radius: isCurrent ? 0 : min(Double(distance) * 0.35, 1.5))
        .animation(LyricsMotion.change, value: isCurrent)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.player.seek(to: line.position - model.offset) }
        .help("双击跳到这一句")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isCurrent || !model.player.clock.isPlaying)) { context in
                LyricLineText(line: line,
                              sung: isCurrent ? lyrics.sungCharacters(line: index, at: model.position(at: context.date)) : nil,
                              size: 34, weight: .bold,
                              accent: accent,
                              base: isCurrent ? .white : .white.opacity(0.85),
                              ruby: ruby)
            }
            if let romaji {
                Text(romaji).font(.system(size: 15)).foregroundStyle(isCurrent ? accent.opacity(0.85) : .white.opacity(0.7))
            }
            if let translation {
                Text(translation).font(.system(size: 20, weight: isCurrent ? .medium : .regular))
                    .foregroundStyle(.white.opacity(isCurrent ? 1 : 0.9))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One curve for the line change: rows resizing and the list scrolling move together, without
/// overshoot (a bounce made the other lines wobble).
private enum LyricsMotion {
    static let change = Animation.easeInOut(duration: 0.45)
}

/// Holds a row drawn at `scale`: lays the row out 1/scale wider (so it wraps where the smaller
/// drawing reaches the edge) and takes only the scaled height. Animatable, so rows grow smoothly.
private struct ScaledRow: Layout {
    var scale: CGFloat
    var animatableData: CGFloat {
        get { scale }
        set { scale = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let width = proposal.width ?? 600
        let size = child.sizeThatFits(ProposedViewSize(width: width / scale, height: nil))
        return CGSize(width: width, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width / scale, height: nil))
    }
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
