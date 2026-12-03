// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Menu bar icon, or the current line when lyrics show in the menu bar.
struct MenuBarLabel: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.displayMode) private var modeRaw = DisplayMode.desktop.rawValue
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true

    var body: some View {
        if modeRaw == DisplayMode.menuBar.rawValue, let lyrics = model.lyrics, let i = model.currentIndex,
           !lyrics.lines[i].content.trimmingCharacters(in: .whitespaces).isEmpty {
            let line = lyrics.lines[i].content
            Text(line.count > 42 ? String(line.prefix(41)) + "…" : line)
        } else {
            Image(nsImage: Self.icon)
        }
    }

    /// The app icon's mark for the menu bar: the note with lyric lines, its left part "sung"
    /// (solid) and the rest faint, as a template image so it follows the menu bar's colour.
    @MainActor static let icon: NSImage = {
        let note = Image(systemName: "music.note.list").font(.system(size: 14, weight: .semibold))
        let mark = ZStack {
            note.opacity(0.45)
            note.mask(alignment: .leading) { Rectangle().frame(width: 7.5) }
        }
        .foregroundStyle(.black)
        .frame(width: 18, height: 16)
        let renderer = ImageRenderer(content: mark)
        renderer.scale = 2
        let image = renderer.nsImage.map { img -> NSImage in
            img.size = NSSize(width: 18, height: 16)
            return img
        } ?? NSImage(systemSymbolName: "music.note.list", accessibilityDescription: nil)!
        image.isTemplate = true
        image.accessibilityDescription = "ZLyrics"
        return image
    }()
}

/// Prototype 03: the menu bar panel.
struct MenuBarPanel: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.displayMode) private var modeRaw = DisplayMode.desktop.rawValue
    @AppStorage(PrefKey.showTranslation) private var showTranslation = true
    @AppStorage(PrefKey.showFurigana) private var showFurigana = true
    @AppStorage(PrefKey.locked) private var locked = false
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            nowPlaying
            currentLine
            displayPicker
            toggles
            offsetSlider
            fixRow
            footer
        }
        .padding(16)
        .frame(width: 340)
    }

    private var nowPlaying: some View {
        HStack(spacing: 12) {
            Group {
                if let art = model.artwork {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "music.note").font(.system(size: 22)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(.quaternary)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(model.track == nil ? "没有在播放" : model.displayTitle).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                if let t = model.track {
                    Text(t.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    Text(sourceLine(t)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text("在任何 app 里放一首歌").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func sourceLine(_ t: NowPlayingTrack) -> String {
        var parts = ["来自 \(t.appName)"]
        switch model.lyricsState {
        case .loaded:
            if let l = model.lyrics {
                parts.append("歌词 \(l.sourceName)")
                if l.hasWordTiming { parts.append("逐字") }
            }
        case .searching: parts.append("正在找歌词")
        case .notFound: parts.append("没找到可靠的歌词")
        case .disabled: parts.append("已设为不显示歌词")
        case .idle: break
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var currentLine: some View {
        if let lyrics = model.lyrics, let i = model.currentIndex {
            VStack(alignment: .leading, spacing: 4) {
                Text(lyrics.lines[i].content).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                if let tr = model.translation(of: i) {
                    Text(tr).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
        }
        if case .running(let engine) = model.translationState {
            Label("正在用\(engine)翻译…", systemImage: "character.bubble").font(.system(size: 12)).foregroundStyle(.secondary)
        } else if case .failed(let message) = model.translationState {
            Label(message, systemImage: "exclamationmark.triangle").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(3)
        }
    }

    private var displayPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("歌词显示在").font(.system(size: 11)).foregroundStyle(.secondary)
            Picker("歌词显示在", selection: $modeRaw) {
                ForEach(DisplayMode.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var toggles: some View {
        VStack(spacing: 8) {
            Toggle("中文译文", isOn: $showTranslation)
                .onChange(of: showTranslation) { _, on in if on { model.translateIfNeeded() } }
            if model.language == "ja" { Toggle("日文注音", isOn: $showFurigana) }
            if model.language == "zh" {
                Toggle("粤语歌（显示粤拼）", isOn: Binding(get: { model.isCantonese }, set: { model.setCantonese($0) }))
            }
            Toggle("锁定（鼠标穿透）", isOn: $locked)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.system(size: 13))
    }

    private var offsetSlider: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("歌词对时").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Text("\(formatOffset(model.offset)) · 只对这首歌").font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { model.offset }, set: { model.setOffset(($0 * 10).rounded() / 10) }), in: -3...3)
                .controlSize(.small)
                .disabled(model.lyrics == nil)
        }
    }

    private var fixRow: some View {
        Button {
            WindowManager.shared.showFixLyrics()
        } label: {
            HStack {
                Text(model.lyricsState == .notFound ? "没找到歌词？歌词搜索" : "歌词不对？歌词搜索")
                Spacer()
                Text(model.candidates.isEmpty ? "›" : "\(model.candidates.count) 个候选 ›").foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.track == nil)
    }

    private var footer: some View {
        HStack {
            Button("打开歌词页") { WindowManager.shared.showLyrics() }
                .keyboardShortcut("l")
            Button("译文") { WindowManager.shared.showTranslations() }
                .help("重新翻译、换回旧版本、逐句修改")
            if let track = model.track, SourceLauncher.canOpen(track) {
                Button("回到 \(track.appName)") { SourceLauncher.open(track) }
                    .help("切到正在放这首歌的 app 或标签页")
            }
            Spacer()
            Button("设置") { WindowManager.shared.showSettings() }
            Button("退出") { NSApp.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .font(.system(size: 13))
        .padding(.top, 4)
    }
}
