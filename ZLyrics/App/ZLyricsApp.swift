// ZLyrics · MPL-2.0

import SwiftUI

@main
struct ZLyricsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel().environmentObject(model)
        } label: {
            MenuBarLabel().environmentObject(model)
        }
        .menuBarExtraStyle(.window)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { WindowManager.shared.showSettings() }.keyboardShortcut(",")
            }
            CommandGroup(before: .windowList) {
                Button("歌词") { WindowManager.shared.showLyrics() }.keyboardShortcut("l")
                Button("歌词搜索…") { WindowManager.shared.showFixLyrics() }
                Button("歌词对时…") { WindowManager.shared.showTiming() }.keyboardShortcut("j", modifiers: [.command, .shift])
                Button("管理译文…") { WindowManager.shared.showTranslations() }.keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            Prefs.register()
            enableBackgroundCursor()
            WindowManager.applyDockIcon()
            WindowManager.shared.start()
            Updater.shared.checkAtLaunch()
        }
    }

    /// Clicking the Dock icon, or opening the app again from Finder/Spotlight while it runs,
    /// brings up the lyrics window — so the app is never "lost" when no lyrics are showing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            if !flag { WindowManager.shared.showLyrics() }
        }
        return true
    }
}

/// Opens the app's windows. ZLyrics is a menu bar app (LSUIElement), so windows are plain AppKit
/// windows hosting SwiftUI, activated explicitly.
@MainActor
final class WindowManager {
    static let shared = WindowManager()

    private var panel: FloatingPanelController?
    private var windows: [String: NSWindow] = [:]

    func start() {
        panel = FloatingPanelController(model: AppModel.shared)
        if !UserDefaults.standard.bool(forKey: PrefKey.onboarded) { showOnboarding() }
        #if DEBUG
        Diagnostics.start()
        #endif
    }

    func showLyrics() {
        show("lyrics", title: String(localized: "歌词"), size: NSSize(width: 1100, height: 700), resizable: true, darkTitleBar: true) {
            LyricsWindowView()
        }
        applyLyricsOnTop()
    }

    /// The lyrics window floats above other windows (and follows to every Space) when pinned.
    func applyLyricsOnTop() {
        guard let w = windows["lyrics"] else { return }
        let on = UserDefaults.standard.bool(forKey: PrefKey.lyricsOnTop)
        w.level = on ? .floating : .normal
        w.collectionBehavior = on ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
    }

    func showFixLyrics() {
        show("fix", title: String(localized: "歌词搜索"), size: NSSize(width: 940, height: 620), resizable: false) {
            FixLyricsView()
        }
    }

    /// The lyrics page with "About this song" open on the right.
    func showSongAbout() {
        UserDefaults.standard.set(true, forKey: PrefKey.lyricsAboutOpen)
        showLyrics()
    }

    func showTiming() {
        show("timing", title: String(localized: "歌词对时"), size: NSSize(width: 440, height: 430), resizable: false) {
            TimingView()
        }
    }

    func showTranslations() {
        show("translations", title: String(localized: "管理译文"), size: NSSize(width: 900, height: 600), resizable: true) {
            TranslationsView()
        }
    }

    func showSettings(_ page: SettingsView.Page? = nil) {
        if let page { SettingsRouter.shared.page = page }
        show("settings", title: String(localized: "ZLyrics 设置"), size: NSSize(width: 760, height: 680), resizable: false) {
            SettingsView()
        }
    }

    func showOnboarding() {
        show("welcome", title: String(localized: "欢迎使用 ZLyrics"), size: NSSize(width: 860, height: 420), resizable: false) {
            OnboardingView(close: { [weak self] in self?.windows["welcome"]?.close() })
        }
    }

    func resetPanelPosition() { panel?.resetPosition() }

    /// Dock icon on (regular app) or off (menu bar only).
    static func applyDockIcon() {
        let policy: NSApplication.ActivationPolicy = Prefs.showDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }

    private func show<Content: View>(_ key: String, title: String, size: NSSize, resizable: Bool, darkTitleBar: Bool = false,
                                     @ViewBuilder content: () -> Content) {
        if let w = windows[key] {
            NSApp.activate()
            w.makeKeyAndOrderFront(nil)
            return
        }
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if resizable { style.insert(.resizable) }
        if darkTitleBar { style.insert(.fullSizeContentView) }
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        w.title = title
        w.isReleasedWhenClosed = false
        if darkTitleBar {
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.appearance = NSAppearance(named: .darkAqua)
        }
        w.contentViewController = NSHostingController(rootView: content().environmentObject(AppModel.shared))
        w.setContentSize(size)
        w.center()
        w.setFrameAutosaveName("ZLyrics.\(key)")
        windows[key] = w
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
    }
}
