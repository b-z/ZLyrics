// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Menu bar icon, or the current line when lyrics show in the menu bar.
struct MenuBarLabel: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.displayMode) private var modeRaw = DisplayMode.desktop.rawValue
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true

    var body: some View {
        if modeRaw == DisplayMode.menuBar.rawValue, let lyrics = model.lyrics, let i = model.currentIndex, lyrics.lines.indices.contains(i),
           !lyrics.lines[i].content.trimmingCharacters(in: .whitespaces).isEmpty {
            let line = lyrics.lines[i].content
            Text(line.count > 42 ? String(line.prefix(41)) + "…" : line)
        } else {
            Image(nsImage: Self.icon)
        }
    }

    /// The app icon's note with lyric lines, as a template image (plain white in a dark menu bar).
    @MainActor static let icon: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        let image = NSImage(systemSymbolName: "music.note.list", accessibilityDescription: "ZLyrics")?
            .withSymbolConfiguration(config) ?? NSImage()
        image.isTemplate = true
        return image
    }()
}

/// The menu bar panel: what plays (with transport), the line being sung, how lyrics show, and
/// the actions as a list.
struct MenuBarPanel: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.displayMode) private var modeRaw = DisplayMode.desktop.rawValue
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true
    @AppStorage(PrefKey.showFurigana) private var showFurigana = true
    @AppStorage(PrefKey.showPinyin) private var showPinyin = false
    @AppStorage(PrefKey.showRomaji) private var showRomaji = false
    @AppStorage(PrefKey.showKoreanRomaji) private var showKoreanRomaji = false
    /// Japanese and Korean romanisation are separate switches: some people want only one.
    private var romajiOn: Binding<Bool> { model.language == "ko" ? $showKoreanRomaji : $showRomaji }
    @AppStorage(PrefKey.locked) private var locked = false
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            nowPlaying.padding(14)
            currentLine.padding(.horizontal, 14).padding(.bottom, 12)
            Divider()
            settings.padding(14)
            Divider()
            actions.padding(6)
            Divider()
            footer.padding(.horizontal, 14).padding(.vertical, 8)
        }
        .frame(width: 320)
    }

    // MARK: Now playing

    private var nowPlaying: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Group {
                    if let art = model.artwork {
                        Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "music.note").font(.system(size: 20)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(.quaternary)
                    }
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.track == nil ? String(localized: "没有在播放") : model.displayTitle)
                        .font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(model.track?.artist ?? String(localized: "在任何 app 里放一首歌"))
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    if let t = model.track {
                        Text(sourceLine(t)).font(.system(size: 10.5)).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            if model.track != nil {
                HStack(spacing: 10) {
                    SeekBar(tint: accent, height: 4, showTimes: false)
                    HStack(spacing: 0) {
                        transport("backward.fill", String(localized: "上一首")) { model.player.previous() }
                        transport(model.player.clock.isPlaying ? "pause.fill" : "play.fill", String(localized: "播放/暂停"), size: 15) { model.player.playPause() }
                        transport("forward.fill", String(localized: "下一首")) { model.player.next() }
                    }
                }
            }
        }
    }

    private func transport(_ symbol: String, _ label: String, size: CGFloat = 12, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func sourceLine(_ t: NowPlayingTrack) -> String {
        var parts = [t.appName]
        switch model.lyricsState {
        case .loaded:
            if let l = model.lyrics {
                parts.append(String(localized: "歌词来自 \(l.sourceName)"))
                if l.hasWordTiming { parts.append(String(localized: "逐字")) }
            }
        case .searching: parts.append(String(localized: "正在找歌词…"))
        case .notFound: parts.append(String(localized: "没找到可靠的歌词"))
        case .disabled: parts.append(String(localized: "已设为不显示歌词"))
        case .idle: break
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var currentLine: some View {
        if let lyrics = model.lyrics, let i = model.currentIndex, lyrics.lines.indices.contains(i),
           !lyrics.lines[i].content.trimmingCharacters(in: .whitespaces).isEmpty {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5).fill(accent).frame(width: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(lyrics.lines[i].content).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                        .textLocale(model.textLocale)
                    if showTranslation, let tr = model.translation(of: i) {
                        Text(tr).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                            .textLocale(LyricsLanguage.translationLocale)
                    }
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        if model.player.reconnecting {
            Label("和播放器的连接断了，正在重连…", systemImage: "bolt.horizontal.circle")
                .font(.system(size: 11)).foregroundStyle(.orange).padding(.top, 8)
        }
        if case .running = model.translationState {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("AI 正在翻译…").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.top, 8)
        } else if case .failed(let message) = model.translationState {
            Label(message, systemImage: "exclamationmark.triangle").font(.system(size: 11)).foregroundStyle(.secondary)
                .lineLimit(2).padding(.top, 8)
        }
    }

    // MARK: Settings

    private var settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("歌词显示在", selection: $modeRaw) {
                ForEach(DisplayMode.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            VStack(spacing: 6) {
                if model.canTranslate {
                    toggle(String(localized: "译文"), "character.bubble", $showTranslation)
                        .onChange(of: showTranslation) { _, on in if on { model.translateIfNeeded() } }
                }
                if model.language == "ja" { toggle(String(localized: "注音"), "textformat.size.smaller", $showFurigana) }
                if model.language == "ja" || model.language == "ko" { toggle(model.language == "ko" ? String(localized: "韩语罗马音") : String(localized: "日语罗马音"), "character", romajiOn) }
                if model.language == "zh" {
                    toggle(String(localized: "拼音"), "text:pīn", Binding(get: { !model.isCantonese && showPinyin }, set: { model.setPinyin($0) }))
                    toggle(String(localized: "粤拼"), "text:jyut6:0.8", Binding(get: { model.isCantonese }, set: { model.setCantonese($0) }))
                }
                toggle(String(localized: "锁定桌面歌词（鼠标穿透）"), "lock", $locked)
                offsetRow
            }
        }
    }

    private func toggle(_ title: String, _ symbol: String, _ value: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Group {
                // "text:pīn": the reading itself as the icon, where no symbol says it as well;
                // "text:jyut6:0.8" also narrows the letters to fit the icon column.
                if symbol.hasPrefix("text:") {
                    let parts = symbol.split(separator: ":")
                    Text(verbatim: String(parts[1])).font(.system(size: 9.5, weight: .semibold, design: .rounded)).fixedSize()
                        .scaleEffect(x: parts.count > 2 ? Double(parts[2]) ?? 1 : 1, y: 1)
                } else {
                    Image(systemName: symbol).font(.system(size: 12))
                }
            }
            .foregroundStyle(.secondary).frame(width: 18)
            Text(title).font(.system(size: 13))
            Spacer()
            Toggle(title, isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
    }

    private var offsetRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "timer").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 18)
            Button("歌词对时") { WindowManager.shared.showTiming() }
                .buttonStyle(.plain).font(.system(size: 13))
                .help("打开对时窗口：跟着唱按空格，或拖动整体移动")
                .pointerStyle(.link)
            Spacer()
            HStack(spacing: 0) {
                Button { model.setOffset(model.offset - 0.1) } label: { Image(systemName: "minus").frame(width: 24, height: 22).contentShape(Rectangle()) }
                    .help("歌词延后 0.1 秒").accessibilityLabel("歌词延后 0.1 秒")
                Text(formatOffset(model.offset)).font(.system(size: 12).monospacedDigit()).frame(minWidth: 48)
                    .onTapGesture(count: 2) { model.setOffset(0) }
                    .help("只对这首歌；双击归零")
                Button { model.setOffset(model.offset + 0.1) } label: { Image(systemName: "plus").frame(width: 24, height: 22).contentShape(Rectangle()) }
                    .help("歌词提前 0.1 秒").accessibilityLabel("歌词提前 0.1 秒")
            }
            .buttonStyle(.plain)
            .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
            .disabled(model.lyrics == nil)
        }
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 0) {
            MenuRow(symbol: "macwindow", title: String(localized: "打开歌词页"), trailing: "⌘L") { WindowManager.shared.showLyrics() }
                .keyboardShortcut("l")
            MenuRow(symbol: "magnifyingglass", title: String(localized: "歌词搜索"),
                    trailing: model.candidates.isEmpty ? nil : String(localized: "\(model.candidates.count) 个候选")) { WindowManager.shared.showFixLyrics() }
                .disabled(model.track == nil)
            if model.canTranslate {
                if model.hasTranslation {
                    MenuRow(symbol: "character.bubble", title: String(localized: "管理译文")) { WindowManager.shared.showTranslations() }
                } else {
                    MenuRow(symbol: "sparkles", title: String(localized: "AI 翻译")) { showTranslation = true; model.translate(force: true) }
                        .disabled({ if case .running = model.translationState { return true }; return false }())
                }
            }
            MenuRow(symbol: "info.circle", title: String(localized: "关于这首歌")) { WindowManager.shared.showSongAbout() }
                .disabled(model.track == nil)
            if let track = model.track, SourceLauncher.canOpen(track) {
                MenuRow(symbol: "arrow.up.forward.app", title: String(localized: "回到 \(track.appName)")) { SourceLauncher.open(track) }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("设置…") { WindowManager.shared.showSettings() }.keyboardShortcut(",")
            Button { WindowManager.shared.showSettings(.sponsor) } label: {
                Label("赞助作者", systemImage: "heart").labelStyle(.titleAndIcon)
            }
            .padding(.leading, 6)
            Spacer()
            Button("退出 ZLyrics") { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
        .buttonStyle(.borderless)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
    }
}

/// A menu-like row: icon, title, an optional hint on the right; highlights under the mouse.
private struct MenuRow: View {
    let symbol: String
    let title: String
    var trailing: String? = nil
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 12)).frame(width: 18)
                    .foregroundStyle(hovering ? Color.white : Color.secondary)
                Text(title).font(.system(size: 13))
                Spacer()
                if let trailing {
                    Text(trailing).font(.system(size: 11)).foregroundStyle(hovering ? Color.white.opacity(0.8) : Color.secondary)
                }
            }
            .foregroundStyle(hovering ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(hovering ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .onHover { hovering = $0 && enabled }
    }
}
