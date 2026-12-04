// ZLyrics · MPL-2.0

import AppKit
import Security

/// Checks GitHub Releases for a newer ZLyrics and installs it: downloads the zip, makes sure the
/// app inside is signed by the same developer, swaps it in place of this one and reopens.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    struct Release: Equatable {
        var version: String
        var notes: String
        var page: URL
        var zip: URL
    }

    enum State: Equatable {
        case idle, checking, upToDate, available(Release), installing, failed(String)
    }

    @Published private(set) var state: State = .idle

    private static let api = URL(string: "https://api.github.com/repos/b-z/ZLyrics/releases/latest")!
    private static let teamID = "T5T7H4N9V9"
    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// At launch, at most once a day, unless turned off in Settings › About.
    func checkAtLaunch() {
        let d = UserDefaults.standard
        guard d.bool(forKey: PrefKey.autoCheckUpdates) else { return }
        if let last = d.object(forKey: PrefKey.lastUpdateCheck) as? Date, Date().timeIntervalSince(last) < 20 * 3600 { return }
        Task {
            try? await Task.sleep(for: .seconds(8))   // let the lyrics come up first
            await check(userInitiated: false)
        }
    }

    /// `userInitiated`: from the Check for Updates button, so "up to date" and errors are shown
    /// and a skipped version is offered again.
    func check(userInitiated: Bool) async {
        if case .installing = state { return }
        state = .checking
        UserDefaults.standard.set(Date(), forKey: PrefKey.lastUpdateCheck)
        do {
            var request = URLRequest(url: Self.api, timeoutInterval: 20)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("ZLyrics/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let release = try Self.parse(data)
            guard Self.isNewer(release.version, than: Self.currentVersion) else {
                state = .upToDate
                return
            }
            state = .available(release)
            if userInitiated || UserDefaults.standard.string(forKey: PrefKey.skippedVersion) != release.version {
                offer(release)
            }
        } catch {
            state = userInitiated ? .failed(String(localized: "连不上 GitHub，稍后再试。")) : .idle
        }
    }

    nonisolated static func parse(_ data: Data) throws -> Release {
        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        struct Latest: Decodable { let tag_name: String; let body: String?; let html_url: URL; let assets: [Asset] }
        let latest = try JSONDecoder().decode(Latest.self, from: data)
        guard let zip = latest.assets.first(where: { $0.name == "ZLyrics.zip" })?.browser_download_url else {
            throw URLError(.resourceUnavailable)
        }
        let version = latest.tag_name.hasPrefix("v") ? String(latest.tag_name.dropFirst()) : latest.tag_name
        return Release(version: version, notes: latest.body ?? "", page: latest.html_url, zip: zip)
    }

    /// "1.0.10" is newer than "1.0.9".
    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    // MARK: Asking

    private func offer(_ release: Release) {
        let alert = NSAlert()
        alert.messageText = String(localized: "ZLyrics \(release.version) 可以更新了")
        let notes = release.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        alert.informativeText = String(localized: "你现在用的是 \(Self.currentVersion)。")
            + (notes.isEmpty ? "" : "\n\n" + String(notes.prefix(900)) + (notes.count > 900 ? "…" : ""))
        alert.addButton(withTitle: String(localized: "安装并重新打开"))
        alert.addButton(withTitle: String(localized: "以后再说"))
        alert.addButton(withTitle: String(localized: "跳过这个版本"))
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn: Task { await install(release) }
        case .alertThirdButtonReturn: UserDefaults.standard.set(release.version, forKey: PrefKey.skippedVersion)
        default: break
        }
    }

    // MARK: Installing

    func install(_ release: Release) async {
        state = .installing
        do {
            try await replaceApp(with: release)
        } catch {
            NSLog("ZLyrics: update failed: \(error)")
            state = .available(release)
            // Whatever went wrong, the download page still works.
            let alert = NSAlert()
            alert.messageText = String(localized: "没能自动安装")
            alert.informativeText = String(localized: "会在浏览器里打开下载页：下载、解压后，把 ZLyrics 拖进「应用程序」替换旧版。")
            alert.runModal()
            NSWorkspace.shared.open(release.page)
        }
    }

    private struct UpdateError: Error { let reason: String }

    private func replaceApp(with release: Release) async throws {
        let target = Bundle.main.bundleURL
        #if DEBUG
        throw UpdateError(reason: "debug builds don't replace themselves")
        #else
        let fm = FileManager.default
        // A scratch folder on the same volume as the app, so the swap is a rename.
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
        defer { try? fm.removeItem(at: work) }
        let (download, response) = try await URLSession.shared.download(from: release.zip)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError(reason: "download failed") }
        let zip = work.appendingPathComponent("ZLyrics.zip")
        try fm.moveItem(at: download, to: zip)
        try await run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path])
        let app = work.appendingPathComponent("ZLyrics.app")
        try Self.verify(app, version: release.version)
        _ = try fm.replaceItemAt(target, withItemAt: app, backupItemName: nil, options: [])
        relaunch(target)
        #endif
    }

    /// Signed by the same developer (Developer ID, this team), the same app, the promised version.
    static func verify(_ app: URL, version: String) throws {
        guard let info = Bundle(url: app)?.infoDictionary,
              info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              info["CFBundleShortVersionString"] as? String == version else { throw UpdateError(reason: "not the expected app") }
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let text = "anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\"" as CFString
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(text, [], &requirement) == errSecSuccess,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), requirement) == errSecSuccess
        else { throw UpdateError(reason: "signature check failed") }
    }

    private func run(_ tool: String, _ args: [String]) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            p.terminationHandler = { p in
                p.terminationStatus == 0 ? c.resume() : c.resume(throwing: UpdateError(reason: "\(tool) exited \(p.terminationStatus)"))
            }
            do { try p.run() } catch { c.resume(throwing: error) }
        }
    }

    /// Opens the new copy once this process has quit.
    private func relaunch(_ app: URL) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", app.path]
        try? p.run()
        NSApp.terminate(nil)
    }
}
