// ZLyrics · MPL-2.0
// Adapted from LyricsX's MediaRemoteAdapterPlayer (https://github.com/b-z/LyricsX, MPL-2.0).

import AppKit
import Combine

struct NowPlayingTrack: Equatable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval?
    var bundleID: String

    /// Short name of the app that plays it, e.g. "Chrome".
    var appName: String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let name = Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String {
            return name.replacingOccurrences(of: "Google ", with: "")
        }
        return bundleID.split(separator: ".").last.map(String.init) ?? ""
    }
}

/// Playback position as an anchor: `time` seconds into the track at `date`, advancing while playing.
struct PlaybackClock: Equatable {
    var isPlaying = false
    var time: TimeInterval = 0
    var date = Date()

    func position(at now: Date = Date()) -> TimeInterval {
        isPlaying ? time + now.timeIntervalSince(date) : time
    }
}

/// System-wide "Now Playing" through mediaremote-adapter
/// (https://github.com/ungive/mediaremote-adapter, BSD-3-Clause).
///
/// Since macOS 15.4 MediaRemote only answers Apple-signed processes. The adapter loads its
/// framework into `/usr/bin/perl` (Apple-signed) and streams JSON, so every player works,
/// including music sites in a browser.
@MainActor
final class NowPlayingService: ObservableObject {

    @Published private(set) var track: NowPlayingTrack?
    @Published private(set) var clock = PlaybackClock()
    @Published private(set) var artwork: NSImage?
    @Published private(set) var available: Bool
    /// Bumped on every seek we ask for, so views can follow the jump (the lyrics page scrolls).
    @Published private(set) var seekCount = 0
    /// The adapter stopped and is being restarted (shown in the menu bar panel).
    @Published private(set) var reconnecting = false
    /// Restarts in a row without any data in between; each waits longer (2 s … 60 s).
    private var restarts = 0

    private let script: URL?
    private let framework: URL?
    private var process: Process?
    private var buffer = Data()
    /// Right after a seek the player can still push the old position; ignore those for a moment.
    private var pendingSeek: (time: TimeInterval, date: Date)?
    /// For a moment after play/pause, small corrections from the player are ignored.
    private var settleUntil = Date.distantPast

    init() {
        let dir = Bundle.main.resourceURL
        let script = dir?.appendingPathComponent("mediaremote-adapter.pl")
        let framework = dir?.appendingPathComponent("MediaRemoteAdapter.framework")
        let fm = FileManager.default
        if let s = script, let f = framework, fm.fileExists(atPath: s.path), fm.fileExists(atPath: f.path) {
            self.script = s
            self.framework = f
            available = true
        } else {
            self.script = nil
            self.framework = nil
            available = false
        }
        #if DEBUG
        if Demo.enabled {
            track = Demo.track
            clock = PlaybackClock(isPlaying: false, time: Demo.time, date: Date())
            artwork = Demo.artwork()
        } else {
            startStream()
        }
        #else
        startStream()
        #endif
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.process?.terminationHandler = nil
                self?.process?.terminate()
            }
        }
    }

    // MARK: Stream

    private func startStream() {
        guard let script, let framework else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework.path, "stream", "--no-diff", "--no-artwork", "--micros", "--debounce=50"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            Task { @MainActor in self?.consume(data) }
        }
        p.terminationHandler = { [weak self] _ in
            // The adapter exits if perl or the framework hiccups; restart it, waiting longer each
            // time it fails again right away, so a broken setup does not spin.
            Task { @MainActor in
                guard let self, self.process === p else { return }
                self.restarts += 1
                self.reconnecting = true
                let wait = min(60, 2 * pow(2, Double(min(self.restarts - 1, 5))))
                if self.restarts > 1 { NSLog("ZLyrics: mediaremote-adapter stopped again (\(self.restarts)); retrying in \(Int(wait)) s") }
                try? await Task.sleep(for: .seconds(wait))
                guard self.process === p else { return }
                self.buffer.removeAll()
                self.startStream()
            }
        }
        do {
            try p.run()
            process = p
        } catch {
            NSLog("ZLyrics: cannot start mediaremote-adapter: \(error)")
        }
    }

    private func consume(_ data: Data) {
        restarts = 0
        if reconnecting { reconnecting = false }
        buffer.append(data)
        while let nl = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard !line.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let payload = obj["payload"] as? [String: Any] else { continue }
            handle(payload)
        }
    }

    private func handle(_ p: [String: Any]) {
        func seconds(_ key: String) -> TimeInterval? {
            (p[key] as? NSNumber).map { $0.doubleValue / 1_000_000 }
        }
        guard let title = p["title"] as? String, !title.isEmpty else {
            if track != nil { track = nil; artwork = nil }
            clock = PlaybackClock()
            return
        }
        let artist = p["artist"] as? String ?? ""
        let album = p["album"] as? String ?? ""
        let bundleID = p["bundleIdentifier"] as? String ?? ""
        let new = NowPlayingTrack(
            id: [bundleID, title, artist, album].joined(separator: "\u{1F}"),
            title: title, artist: artist, album: album,
            duration: seconds("durationMicros"), bundleID: bundleID)

        let playing = (p["playing"] as? Bool) ?? false
        let reported = seconds("elapsedTimeMicros") ?? 0
        var elapsed = reported
        if playing, let ts = seconds("timestampEpochMicros") {
            elapsed += Date().timeIntervalSince1970 - ts
        }
        let sameTrack = new.id == track?.id
        if sameTrack && playing != clock.isPlaying {
            // Play/pause: browsers often resend the elapsed time with the old timestamp (so it
            // runs ahead by the length of the pause) or a stale one. The position we were
            // showing is right unless the report is clearly elsewhere (a seek).
            let ours = clock.position()
            if abs(reported - ours) < 2 || abs(elapsed - ours) < 2 { elapsed = ours }
            settleUntil = Date().addingTimeInterval(2.5)
        } else if sameTrack, Date() < settleUntil, abs(elapsed - clock.position()) < 2 {
            // Follow-up reports right after play/pause wobble by a second or so; keep ours.
            elapsed = clock.position()
        }
        let state = PlaybackClock(isPlaying: playing, time: elapsed, date: Date())

        if new.id != track?.id {
            pendingSeek = nil
            track = new
            artwork = nil
            fetchArtwork(for: new.id)
        } else if new.duration != track?.duration {
            track = new
        }
        if let seek = pendingSeek {
            let since = Date().timeIntervalSince(seek.date)
            if since > 3 {
                pendingSeek = nil
            } else {
                let expected = seek.time + (playing ? since : 0)
                if abs(elapsed - expected) > 2 { return }
                pendingSeek = nil
            }
        }
        if clock.isPlaying != state.isPlaying || abs(clock.position() - state.time) > 0.3 {
            clock = state
        }
    }

    private func fetchArtwork(for trackID: String) {
        guard let script, let framework else { return }
        Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            p.arguments = [script.path, framework.path, "get"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let base64 = obj["artworkData"] as? String,
                  let imageData = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
                  let image = NSImage(data: imageData) else { return }
            await MainActor.run {
                guard let self, self.track?.id == trackID else { return }
                self.artwork = image
            }
        }
    }

    // MARK: Commands

    func seek(to time: TimeInterval) {
        let target = max(0, time)
        pendingSeek = (target, Date())
        run(["seek", String(Int(target * 1_000_000))])
        clock = PlaybackClock(isPlaying: clock.isPlaying, time: target, date: Date())
        seekCount += 1
    }

    func playPause() { run(["send", "2"]) }
    func next() { run(["send", "4"]) }
    func previous() { run(["send", "5"]) }

    private func run(_ args: [String]) {
        guard let script, let framework else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework.path] + args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }
}
