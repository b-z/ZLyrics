// ZLyrics · MPL-2.0

import AppKit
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
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            MainActor.assumeIsolated { dump(to: url) }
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
