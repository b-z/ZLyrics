// ZLyrics · MPL-2.0

// Debug builds only: the hooks below never ship in a release.
#if DEBUG

import AppKit
import SwiftUI
import Combine
import LyricsService

/// Debug hook: `ZL_DIAG_DIR=/some/dir` makes the app write `state.json` and PNG snapshots of its
/// windows there every few seconds, rendered in-process (no screen recording permission).
/// `ZL_DIAG_OPEN=1` also opens the lyrics, fix and settings windows at launch.
@MainActor
enum Diagnostics {
    private static var menuWindow: NSWindow?
    static func start() {
        guard let dir = ProcessInfo.processInfo.environment["ZL_DIAG_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if ProcessInfo.processInfo.environment["ZL_DIAG_OPEN"] == "1" {
            WindowManager.shared.showLyrics()
            WindowManager.shared.showFixLyrics()
            WindowManager.shared.showSettings()
            WindowManager.shared.showTranslations()
        }
        if let about = ProcessInfo.processInfo.environment["ZL_DIAG_ABOUT"] {
            // "show": opens "About this song"; "1": also asks the AI (really calls it; web search
            // costs a cent at most).
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                MainActor.assumeIsolated {
                    if about == "demo" {
                        // The demo song in the lyrics page, its sidebar open with a made-up introduction.
                        UserDefaults.standard.set(true, forKey: PrefKey.lyricsAboutOpen)
                        WindowManager.shared.showLyrics()
                        SongAboutModel.shared.showDemo(SongAbout(
                            text: String(localized: "「Sous la même lune」は、ZLyrics のデモ用に作られた架空のフレンチ・ポップです。夏の終わりの港町で、同じ月を見上げる離れた二人を描いています。アコースティックギターと小さなストリングスだけの静かな編曲で、サビでは「同じ月の下にいる」という一行が繰り返されます。"),
                            model: "OpenRouter · nvidia/nemotron-3-ultra-550b-a55b:free", language: "ja", date: Date(), web: true,
                            sources: [.init(title: "Wikipedia", url: URL(string: "https://fr.wikipedia.org/")!),
                                      .init(title: "Discogs", url: URL(string: "https://www.discogs.com/")!)]))
                    } else {
                        WindowManager.shared.showSongAbout()
                        if about == "1" { SongAboutModel.shared.generate() }
                    }
                }
            }
        }
        if let search = ProcessInfo.processInfo.environment["ZL_DIAG_SEARCH"] {
            // "1": search for the playing track; "歌名|歌手": search those words.
            let p = search.split(separator: "|").map(String.init)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                MainActor.assumeIsolated {
                    if p.count == 2 { AppModel.shared.searchCandidates(title: p[0], artist: p[1]) } else { AppModel.shared.searchCandidates() }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                MainActor.assumeIsolated {
                    for (k, c) in AppModel.shared.candidates.enumerated() {
                        NSLog("ZLyrics diag candidate \(k): \(c.metadata.service?.rawValue ?? "?") lines=\(c.lines.count) romanization=\(c.interleavesRomanization)")
                    }
                }
            }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_MENU"] == "1" {
            // The menu bar panel in an ordinary window, so the snapshots include it (菜单.png).
            let host = NSHostingController(rootView: MenuBarPanel().environmentObject(AppModel.shared).background(Color(white: 0.17)).environment(\.colorScheme, .dark))
            let w = NSWindow(contentViewController: host)
            w.title = "菜单"
            w.appearance = NSAppearance(named: .darkAqua)
            w.makeKeyAndOrderFront(nil)
            menuWindow = w
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_PROVIDERS"] == "1" { probeProviders() }
        if ProcessInfo.processInfo.environment["ZL_DIAG_CANTONESE"] == "1" {
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { AppModel.shared.previewCantonese() } }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_TRANSLATE"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { MainActor.assumeIsolated { AppModel.shared.translate(force: true) } }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_PROMPT"] == "1" {
            // Logs the prompt that「用 ChatGPT 等自己翻译」copies.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                MainActor.assumeIsolated { NSLog("ZLyrics prompt:\n\(AppModel.shared.manualTranslationPrompt() ?? "-")") }
            }
        }
        if let list = ProcessInfo.processInfo.environment["ZL_DIAG_TARGETS"] {
            // Switch the translation target as the Settings picker does, one code after another,
            // wait for each translation, log two lines, then put the user's own choice back.
            Task { @MainActor in
                let m = AppModel.shared
                let original = UserDefaults.standard.string(forKey: PrefKey.translationTarget)
                try? await Task.sleep(for: .seconds(6))
                for code in list.split(separator: ",").map(String.init) {
                    UserDefaults.standard.set(code, forKey: PrefKey.translationTarget)
                    m.targetChanged()
                    let start = Date()
                    try? await Task.sleep(for: .seconds(1))
                    while Date().timeIntervalSince(start) < 180 {
                        if case .running = m.translationState { try? await Task.sleep(for: .seconds(1)); continue }
                        break
                    }
                    let rows = m.lyrics.map { l in m.translatableIndices(l).prefix(2).map { m.translation(of: $0) ?? "-" } } ?? []
                    NSLog("ZLyrics target \(code): song=\(m.language ?? "?") can=\(m.canTranslate) state=\(m.translationState) \(String(format: "%.0f", Date().timeIntervalSince(start)))s versions=\(m.translations.versions.map { "\($0.targetLanguage)/\($0.source)\($0.id == m.translations.current ? "*" : "")" }) lines=\(rows)")
                    try? await Task.sleep(for: .seconds(4))
                }
                if let original { UserDefaults.standard.set(original, forKey: PrefKey.translationTarget) } else { UserDefaults.standard.removeObject(forKey: PrefKey.translationTarget) }
                m.targetChanged()
                NSLog("ZLyrics target done, restored \(original ?? "default")")
            }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_VERSIONS"] == "1" {
            // After a retranslation: switch back to the oldest version, edit its first line, log.
            Task { @MainActor in
                let m = AppModel.shared
                @MainActor func log(_ step: String) {
                    let h = m.translations
                    NSLog("ZLyrics versions \(step): \(h.versions.map { "\($0.source)\($0.id == h.current ? "*" : "")\($0.edited ? "(改)" : "")" }) line0=\(m.translation(of: m.lyrics.map { m.translatableIndices($0).first ?? 0 } ?? 0) ?? "-")")
                }
                try? await Task.sleep(for: .seconds(3)); log("start")
                m.translate(force: true)
                while true { try? await Task.sleep(for: .seconds(1)); if case .running = m.translationState { continue }; break }
                log("translated \(m.translationState)")
                guard let first = m.translations.versions.first, let lyrics = m.lyrics, let line = m.translatableIndices(lyrics).first else { return }
                m.useTranslation(first.id); log("use oldest")
                let before = m.translationRows(first.id).first?.translation ?? ""
                m.editTranslation(first.id, line: line, text: "（测试改动）"); log("edited")
                m.editTranslation(first.id, line: line, text: before); log("restored")
            }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_KARAOKE"] == "1" { renderKaraokeSamples(to: url) }
        if ProcessInfo.processInfo.environment["ZL_DIAG_STYLES"] == "1" { StyleSheet.render(to: url) }
        if let list = ProcessInfo.processInfo.environment["ZL_DIAG_ACCENT"] {
            // "a.jpg;b.png": logs the cover colour picked from each image.
            for path in list.split(separator: ";").map(String.init) {
                let r = NSImage(contentsOfFile: path).flatMap(ArtworkColor.analyse)
                NSLog("ZLyrics accent: \((path as NSString).lastPathComponent) → \(r.map { String(format: "h%.0f° s%.2f b%.2f", $0.h * 360, $0.s, $0.b) } ?? "none")")
            }
            let paths = list.split(separator: ";").map(String.init)
            let sheet = HStack(spacing: 14) {
                ForEach(paths, id: \.self) { path in
                    let image = NSImage(contentsOfFile: path) ?? NSImage()
                    VStack(spacing: 6) {
                        Image(nsImage: image).resizable().aspectRatio(1, contentMode: .fill).frame(width: 150, height: 150).clipped()
                        Text("歌词示例 Lyrics").font(.system(size: 18, weight: .bold))
                            .foregroundStyle(ArtworkColor.accent(from: image) ?? Color.gray)
                        Text(ArtworkColor.accent(from: image) == nil ? "（用手选的颜色）" : " ").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .padding(16)
            .background(Color(red: 0.12, green: 0.13, blue: 0.16))
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 2
            if let img = renderer.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: url.appendingPathComponent("accents.png"))
            }
        }
        if let spec = ProcessInfo.processInfo.environment["ZL_DIAG_TITLE"] {
            // "title|artist|seconds;title|artist|seconds": logs what TitleLookup recovers.
            Task {
                for item in spec.split(separator: ";") {
                    let p = item.split(separator: "|").map(String.init)
                    let info = searchInfo(title: p[0], artist: p[1])
                    let found = await TitleLookup.originalTitle(title: info.title, artist: info.artist, duration: Double(p[2]))
                    NSLog("ZLyrics title lookup: \(p[0]) → \(found ?? "nil")")
                }
            }
        }
        if let file = ProcessInfo.processInfo.environment["ZL_DIAG_ESTIMATE"] {
            // Logs the paid-model estimate for a .lrcx file's lines.
            Task { @MainActor in
                let text = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
                let lines = Lyrics(text)?.lines.map(\.content).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? []
                let usd = await PaidConfirmation.estimateDollars(model: Prefs.paidModel, title: "test", lines: lines)
                NSLog("ZLyrics estimate: \(lines.count) lines, $\(usd ?? -1)")
            }
        }
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            MainActor.assumeIsolated { dump(to: url) }
        }
    }

    /// Renders a sample line at a few fractional progress values (karaoke fill check).
    private static func renderKaraokeSamples(to dir: URL) {
        let line = LyricsLine(content: "Take me to your heart 带我走进你心里", position: 0)
        let long = LyricsLine(content: "Take me to your heart, take me to your soul, give me your hand before I'm old", position: 0)
        var ja = LyricsLine(content: "夢が大きすぎて寝た子を起こす子守唄を今夜も歌っている", position: 0)
        ja.attachments.furigana = nil
        let accent = Color(hex: "#F2B66D")
        let view = VStack(alignment: .leading, spacing: 12) {
            ForEach([2.3, 5.5, 8.8, 23.4, 25.7], id: \.self) { sung in
                LyricLineText(line: line, sung: sung, size: 34, accent: accent, mode: .karaoke)
            }
            // Wrapped (lyrics page): fill follows each row.
            LyricLineText(line: long, sung: 52.5, size: 34, weight: .bold, accent: accent, mode: .karaoke).frame(width: 520, alignment: .leading)
            LyricLineText(line: ja, sung: 16.5, size: 34, weight: .bold, accent: accent, ruby: .furigana, mode: .karaoke).frame(width: 520, alignment: .leading)
            // Desktop text style on white and on a busy light background.
            HStack(spacing: 0) {
                LyricLineText(line: line, sung: 8.8, size: 34, accent: accent, mode: .karaoke).desktopTextStyle(.outline, accent: accent).padding(16).background(.white)
                LyricLineText(line: line, sung: 8.8, size: 34, accent: accent, mode: .karaoke).desktopTextStyle(.outline, accent: accent).padding(16).background(Color(white: 0.85))
            }
        }
        .padding(20)
        .background(Color(red: 0.12, green: 0.13, blue: 0.16))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("karaoke.png"))
        }
    }

    private static var probes = Set<AnyCancellable>()

    /// Logs how many results each source returns for a well-known song.
    private static func probeProviders() {
        let parts = (ProcessInfo.processInfo.environment["ZL_PROBE"] ?? "Let It Be|The Beatles|243").split(separator: "|").map(String.init)
        let request = LyricsSearchRequest(searchTerm: .info(title: parts[0], artist: parts[1]), duration: Double(parts[2]) ?? 0, limit: 3)
        for service in LyricsProviders.Service.allCases {
            let start = Date()
            var count = 0
            LyricsProviders.Group(service: [service]).lyricsPublisher(request: request)
                .sink(receiveCompletion: { c in
                    NSLog("ZLyrics probe \(service.rawValue): \(count) results in \(String(format: "%.1f", Date().timeIntervalSince(start)))s \(c)")
                }, receiveValue: { _ in count += 1 })
                .store(in: &probes)
        }
    }

    private static func dump(to dir: URL) {
        let m = AppModel.shared
        var state: [String: Any] = [
            "track": m.track.map { ["title": $0.title, "artist": $0.artist, "app": $0.appName, "duration": $0.duration ?? -1] } ?? NSNull(),
            "playing": m.player.clock.isPlaying,
            "position": m.player.clock.position(),
            "lyricsState": "\(m.lyricsState)",
            "translationState": "\(m.translationState)",
            "language": m.language ?? "",
            "textLocale": m.textLocale?.identifier ?? "",
            "candidates": m.candidates.count,
            "offset": m.offset,
            "adapter": m.player.available,
            "artworkAccent": m.artworkAccent.flatMap { NSColor($0).usingColorSpace(.sRGB) }.map {
                String(format: "#%02X%02X%02X", Int($0.redComponent * 255), Int($0.greenComponent * 255), Int($0.blueComponent * 255))
            } ?? "none",
        ]
        if let l = m.lyrics, let i = m.currentIndex {
            state["source"] = l.sourceName
            state["currentLine"] = l.lines[i].content
            state["translation"] = m.translation(of: i) ?? ""
        }
        if let data = try? JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: dir.appendingPathComponent("state.json"))
        }
        for (i, w) in NSApp.windows.enumerated() where w.isVisible {
            guard let view = w.contentView, view.bounds.width > 10,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let name = (w.title.isEmpty ? "window\(i)" : w.title).replacingOccurrences(of: "/", with: "-")
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
        }
    }
}

/// Design sheet for the desktop lyrics text style: every option over several backgrounds.
@MainActor
private enum StyleSheet {
    static let accent = Color(hex: UserDefaults.standard.string(forKey: PrefKey.accent) ?? "#8FD3C8")
    static let cell = CGSize(width: 500, height: 132)
    static let line = LyricsLine(content: "夢が大きすぎて 眠れない夜", position: 0)

    static let options: [(name: String, note: String)] = DesktopTextStyle.allCases.enumerated().map {
        ("\(["A", "B", "C", "D", "E", "F"][$0.offset]) \($0.element.title)", $0.element.note)
    }

    static let backgrounds = ["白色文档", "浅灰界面", "深色编辑器", "明亮天空", "海岸照片"]

    static func render(to dir: URL) {
        let sheet = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 190, height: 34)
                ForEach(backgrounds, id: \.self) { Text($0).font(.system(size: 15, weight: .semibold)).frame(width: cell.width, height: 34) }
            }
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(option.name).font(.system(size: 15, weight: .bold))
                        Text(option.note).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 190, alignment: .leading)
                    ForEach(backgrounds.indices, id: \.self) { b in
                        sample(option: i, background: b)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(white: 0.96))
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("styles.png"))
        }
    }

    private static func sample(option: Int, background: Int) -> some View {
        ZStack {
            backdrop(background)
            lyrics(option: option, background: background)
        }
        .frame(width: cell.width, height: cell.height)
        .clipped()
        .overlay(Rectangle().stroke(Color.black.opacity(0.08)))
    }

    private static func lyrics(option: Int, background: Int) -> some View {
        let main = LyricLineText(line: line, sung: 6.4, size: 30, accent: accent, mode: .karaoke)
        let sub = Text("梦想太过宏大，夜里睡不着").font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.95))
        return VStack(spacing: 6) { main; sub }
            .desktopTextStyle(DesktopTextStyle.allCases[option], accent: accent,
                              glassBackdrop: AnyView(backdrop(background).frame(width: cell.width, height: cell.height)))
    }

    @ViewBuilder
    private static func backdrop(_ i: Int) -> some View {
        switch i {
        case 0:
            ZStack(alignment: .topLeading) {
                Color.white
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(0..<9, id: \.self) { k in
                        RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(k == 0 ? 0.7 : 0.18))
                            .frame(width: [300, 460, 430, 470, 380, 450, 410, 460, 300][k], height: k == 0 ? 12 : 7)
                    }
                }
                .padding(14)
            }
        case 1:
            ZStack(alignment: .topLeading) {
                Color(white: 0.92)
                HStack(spacing: 10) {
                    ForEach(0..<6, id: \.self) { k in
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 8).fill([Color.blue, .orange, .green, .pink, .purple, .gray][k].opacity(0.55)).frame(width: 64, height: 64)
                            RoundedRectangle(cornerRadius: 2).fill(.black.opacity(0.3)).frame(width: 50, height: 6)
                        }
                    }
                }
                .padding(16)
            }
        case 2:
            ZStack(alignment: .topLeading) {
                Color(red: 0.12, green: 0.13, blue: 0.16)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(0..<9, id: \.self) { k in
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 2).fill(Color.purple.opacity(0.7)).frame(width: CGFloat(30 + k * 7 % 40), height: 7)
                            RoundedRectangle(cornerRadius: 2).fill(Color.green.opacity(0.55)).frame(width: CGFloat(80 + k * 37 % 200), height: 7)
                            RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.4)).frame(width: CGFloat(40 + k * 53 % 160), height: 7)
                        }
                    }
                }
                .padding(14)
            }
        default:
            if i == 3 {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.55, green: 0.78, blue: 0.97), Color(red: 0.86, green: 0.93, blue: 0.99)], startPoint: .top, endPoint: .bottom)
                    ForEach(0..<7, id: \.self) { k in
                        Ellipse().fill(.white.opacity(0.95))
                            .frame(width: CGFloat(110 + k * 23 % 90), height: CGFloat(40 + k * 17 % 30))
                            .offset(x: CGFloat(k * 83 % 460) - 230, y: CGFloat(k * 29 % 90) - 40)
                            .blur(radius: 9)
                    }
                }
            } else if let img = NSImage(contentsOfFile: "/System/Library/Desktop Pictures/.thumbnails/Big Sur Coastline.heic") {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: cell.width, height: cell.height).clipped()
            } else {
                LinearGradient(colors: [.cyan, .white, .orange], startPoint: .leading, endPoint: .trailing)
            }
        }
    }
}


#endif
