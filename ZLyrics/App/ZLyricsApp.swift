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
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            WindowManager.shared.start()
        }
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
        Diagnostics.start()
    }

    func showLyrics() {
        show("lyrics", title: "歌词", size: NSSize(width: 1100, height: 700), resizable: true, darkTitleBar: true) {
            LyricsWindowView()
        }
    }

    func showFixLyrics() {
        show("fix", title: "换一份歌词", size: NSSize(width: 900, height: 600), resizable: false) {
            FixLyricsView()
        }
    }

    func showSettings() {
        show("settings", title: "ZLyrics 设置", size: NSSize(width: 720, height: 500), resizable: false) {
            SettingsView()
        }
    }

    func showOnboarding() {
        show("welcome", title: "欢迎使用 ZLyrics", size: NSSize(width: 860, height: 420), resizable: false) {
            OnboardingView(close: { [weak self] in self?.windows["welcome"]?.close() })
        }
    }

    func resetPanelPosition() { panel?.resetPosition() }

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
