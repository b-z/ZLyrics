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
        .onReceive(model.player.$artwork) { tint = $0.flatMap(averageColor) ?? Color(red: 0.35, green: 0.24, blue: 0.45) }
    }

    // MARK: Left

    private var songColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            Group {
                if let art = model.player.artwork {
                    Image(nsImage: art).resizable().aspectRatio(1, contentMode: .fill)
                } else {
                    ZStack { Color.white.opacity(0.08); Image(systemName: "music.note").font(.system(size: 54)).foregroundStyle(.white.opacity(0.5)) }
                }
            }
            .frame(width: 260, height: 260)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.45), radius: 30, y: 16)

            VStack(alignment: .leading, spacing: 4) {
                Text(model.track?.title ?? "没有在播放").font(.system(size: 22, weight: .bold)).lineLimit(2)
                Text(model.track?.artist ?? "").font(.system(size: 15)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
            }

            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                let duration = model.track?.duration ?? 0
                let pos = model.player.clock.position(at: context.date)
                VStack(spacing: 6) {
                    ProgressView(value: duration > 0 ? min(pos, duration) : 0, total: max(duration, 1))
                        .tint(.white)
                    HStack {
                        Text(formatTime(pos))
                        Spacer()
                        Text(duration > 0 ? formatTime(duration) : "--:--")
                    }
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.68))
                }
            }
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
                PillButton(title: "译文", active: showTranslation) {
                    showTranslation.toggle()
                    if showTranslation { model.translateIfNeeded() }
                }
                if model.language == "ja" {
                    PillButton(title: "注音", active: showFurigana) { showFurigana.toggle() }
                    PillButton(title: "罗马音", active: showRomaji) { showRomaji.toggle() }
                }
                if model.language == "zh" {
                    PillButton(title: "粤拼", active: model.isCantonese && showJyutping) {
                        if model.isCantonese && showJyutping { model.setCantonese(false) } else { showJyutping = true; model.setCantonese(true) }
                    }
                    .help("这首是粤语歌：每个字上面显示粤拼。同一歌手的其他歌会自动打开。")
                }
                PillButton(title: "换一份") { WindowManager.shared.showFixLyrics() }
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
                    LazyVStack(alignment: .leading, spacing: 26) {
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
                    withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(index, anchor: UnitPoint(x: 0, y: 0.35)) }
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
                    PillButton(title: "挑一份歌词") { WindowManager.shared.showFixLyrics() }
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
        return VStack(alignment: .leading, spacing: 6) {
            if isCurrent {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.player.clock.isPlaying)) { context in
                    LyricLineText(line: line, sung: lyrics.sungCharacters(line: index, at: model.position(at: context.date)),
                                  size: 36, weight: .bold, accent: .white, base: .white.opacity(0.45),
                                  ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping))
                }
            } else {
                LyricLineText(line: line, sung: nil, size: 24, accent: .white, ruby: model.ruby(furigana: showFurigana, jyutping: showJyutping))
            }
            if showRomaji, model.language == "ja", let r = model.romaji(of: index) {
                Text(r).font(.system(size: isCurrent ? 15 : 13)).foregroundStyle(.white.opacity(0.7))
            }
            if showTranslation, let tr = model.translation(of: index) {
                Text(tr).font(.system(size: isCurrent ? 19 : 15)).foregroundStyle(.white.opacity(0.9))
            }
        }
        .opacity(isCurrent ? 1 : max(0.3, 0.6 - Double(distance) * 0.06))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.player.seek(to: line.position - model.offset) }
        .help("双击跳到这一句")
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
