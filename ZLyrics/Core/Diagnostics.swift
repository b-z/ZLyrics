// ZLyrics · MPL-2.0

import AppKit
import SwiftUI
import Combine
import LyricsService

/// Debug hook: `ZL_DIAG_DIR=/some/dir` makes the app write `state.json` and PNG snapshots of its
/// windows there every few seconds, rendered in-process (no screen recording permission).
/// `ZL_DIAG_OPEN=1` also opens the lyrics, fix and settings windows at launch.
@MainActor
enum Diagnostics {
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
        if ProcessInfo.processInfo.environment["ZL_DIAG_SEARCH"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { AppModel.shared.searchCandidates() } }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_PROVIDERS"] == "1" { probeProviders() }
        if ProcessInfo.processInfo.environment["ZL_DIAG_CANTONESE"] == "1" {
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { AppModel.shared.previewCantonese() } }
        }
        if ProcessInfo.processInfo.environment["ZL_DIAG_TRANSLATE"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { MainActor.assumeIsolated { AppModel.shared.translate(force: true) } }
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
        let view = VStack(alignment: .leading, spacing: 12) {
            ForEach([2.3, 5.5, 8.8, 23.4, 25.7], id: \.self) { sung in
                LyricLineText(line: line, sung: sung, size: 34, accent: Color(hex: "#F2B66D"))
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
            "candidates": m.candidates.count,
            "offset": m.offset,
            "adapter": m.player.available,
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
