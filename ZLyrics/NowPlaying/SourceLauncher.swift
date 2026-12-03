// ZLyrics · MPL-2.0

import AppKit

/// Brings the player of the current track to the front. For a browser it also switches to the tab
/// that plays (matched by the song's title, else by a known music site), through AppleScript —
/// macOS asks once for permission to control the browser.
@MainActor
enum SourceLauncher {
    private static let chromium: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
    ]
    private static let safari: Set<String> = ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]
    private static let musicSites = ["music.youtube.com", "open.spotify.com", "music.apple.com", "soundcloud.com",
                                     "music.163.com", "y.qq.com", "youtube.com/watch", "bandcamp.com"]

    static func canOpen(_ track: NowPlayingTrack?) -> Bool {
        guard let track, !track.bundleID.isEmpty else { return false }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: track.bundleID) != nil
    }

    static func open(_ track: NowPlayingTrack) {
        if chromium.contains(track.bundleID) || safari.contains(track.bundleID) {
            if selectTab(bundleID: track.bundleID, title: track.title) { return }
        }
        activate(track.bundleID)
    }

    private static func activate(_ bundleID: String) {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            app.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Two passes: a tab whose title has the song in it, then a tab on a music site.
    private static func selectTab(bundleID: String, title: String) -> Bool {
        let song = escape(String(title.prefix(40)))
        let sites = "{" + musicSites.map { "\"\($0)\"" }.joined(separator: ", ") + "}"
        let isSafari = safari.contains(bundleID)
        let select = isSafari ? "set current tab of w to t" : "set active tab index of w to i"
        let tabTitle = isSafari ? "name of t" : "title of t"
        let script = """
        tell application id "\(bundleID)"
            repeat with pass from 1 to 2
                repeat with w in windows
                    set i to 0
                    repeat with t in tabs of w
                        set i to i + 1
                        set hit to false
                        if pass is 1 then
                            if "\(song)" is not "" and (\(tabTitle) contains "\(song)") then set hit to true
                        else
                            set u to URL of t
                            repeat with s in \(sites)
                                if u contains (s as text) then set hit to true
                            end repeat
                        end if
                        if hit then
                            \(select)
                            set index of w to 1
                            activate
                            return "ok"
                        end if
                    end repeat
                end repeat
            end repeat
        end tell
        return "none"
        """
        var error: NSDictionary?
        let result = NSAppleScript(source: script)?.executeAndReturnError(&error)
        if let error { NSLog("ZLyrics: switching to the player tab failed: \(error)") }
        return result?.stringValue == "ok"
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
