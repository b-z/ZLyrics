// ZLyrics · MPL-2.0

import AppKit
import SwiftUI
import Combine

/// Lets the SwiftUI content move its borderless panel with the mouse.
struct PanelDrag {
    var changed: () -> Void
    var ended: () -> Void
    /// The content's natural size; the panel follows it.
    var resized: (CGSize) -> Void
    /// Where the lyrics text itself is, in the content's coordinates (top-left origin).
    var lyricsMoved: (CGRect) -> Void
}

/// Whether the mouse is over the lyrics. The controller tracks it (the window ignores the mouse
/// elsewhere, so SwiftUI's own hover tracking would miss the exit).
final class PanelHover: ObservableObject {
    @Published var inside = false
}

private final class LyricsPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Owns the floating panel: a borderless, non-activating window anchored at its bottom centre.
///
/// The window keeps a fixed size and only moves when dragged: resizing it for every lyric line made
/// AppKit's update-constraints pass loop on the hosting view and crash. Instead the mouse passes
/// through everywhere except over the lyrics themselves (and everywhere when locked).
@MainActor
final class FloatingPanelController: NSObject {

    private let panel: LyricsPanel
    private let model: AppModel
    private var cancellables = Set<AnyCancellable>()
    private var dragStart: (mouse: NSPoint, anchor: NSPoint)?
    private var dragging = false
    private let hover = PanelHover()
    /// Transparent canvas the lyrics are drawn in; grows (never shrinks) if a line is wider.
    private var canvas = CGSize(width: 1600, height: 520)
    private var fullScreenHidden = false

    /// Bottom centre of the lyrics, in screen coordinates.
    private var anchor: NSPoint {
        didSet {
            UserDefaults.standard.set(anchor.x, forKey: "anchorX")
            UserDefaults.standard.set(anchor.y, forKey: "anchorY")
        }
    }

    init(model: AppModel) {
        self.model = model
        let d = UserDefaults.standard
        if d.object(forKey: "anchorX") != nil {
            anchor = NSPoint(x: d.double(forKey: "anchorX"), y: d.double(forKey: "anchorY"))
        } else {
            let f = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            anchor = NSPoint(x: f.midX, y: f.minY + 90)
        }
        panel = LyricsPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 80),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false

        let drag = PanelDrag(changed: { [weak self] in self?.dragChanged() },
                             ended: { [weak self] in self?.dragStart = nil; self?.dragging = false },
                             resized: { [weak self] size in
                                 // Outside the current layout pass, or AppKit recurses.
                                 DispatchQueue.main.async { self?.contentSize = size }
                             },
                             lyricsMoved: { [weak self] rect in
                                 DispatchQueue.main.async { self?.lyricsFrame = rect }
                             })
        let host = NSHostingView(rootView: FloatingLyricsView(drag: drag, hover: hover).environmentObject(model))
        host.sizingOptions = []
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        panel.contentView = host

        let defaults = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in () }
        Publishers.Merge3(model.objectWillChange.map { _ in () }, defaults, Just(()))
            .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.updateVisibility() }
            .store(in: &cancellables)
        Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.checkFullScreen() }
            .store(in: &cancellables)
        Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.updateMousePassThrough() }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.keepOnScreen() }
        }
    }

    // MARK: Visibility

    private func updateVisibility() {
        updateMousePassThrough()
        let shouldShow = Prefs.displayMode == .desktop
            && model.track != nil
            && model.lyricsState != .disabled
            && !(Prefs.hideWhenPaused && !model.player.clock.isPlaying)
            && !fullScreenHidden
        if shouldShow && !panel.isVisible {
            place()
            panel.orderFrontRegardless()
        } else if !shouldShow && panel.isVisible {
            panel.orderOut(nil)
        }
    }

    /// Hides the lyrics while the frontmost app shows a full-screen window (video, slides).
    private func checkFullScreen() {
        var hidden = false
        if Prefs.hideInFullScreen, let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier != Bundle.main.bundleIdentifier,
           let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            let screens = NSScreen.screens.map(\.frame.size)
            hidden = list.contains { info in
                guard (info[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier,
                      (info[kCGWindowLayer as String] as? Int) == 0,
                      let b = info[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
                let size = CGSize(width: b["Width"] ?? 0, height: b["Height"] ?? 0)
                return screens.contains { $0 == size }
            }
        }
        if hidden != fullScreenHidden {
            fullScreenHidden = hidden
            updateVisibility()
        }
    }

    // MARK: Position

    /// The lyrics' natural size, including the 30pt shadow margin.
    private var contentSize = CGSize(width: 400, height: 80) {
        didSet {
            guard contentSize != oldValue else { return }
            if contentSize.width > canvas.width || contentSize.height > canvas.height {
                canvas = CGSize(width: max(canvas.width, ceil(contentSize.width) + 200), height: max(canvas.height, ceil(contentSize.height) + 100))
                place()
            }
            updateMousePassThrough()
        }
    }

    /// The lyrics text in the hosting view (top-left origin); the plate is larger.
    private var lyricsFrame: CGRect?
    /// The plate stays up a moment after the mouse leaves; it still catches the mouse till then.
    private var plateUntil = Date.distantPast

    /// Where the hover plate (controls included) is on screen.
    private var plateRect: NSRect {
        NSRect(x: anchor.x - contentSize.width / 2 + 30, y: anchor.y,
               width: max(0, contentSize.width - 60), height: max(0, contentSize.height - 60))
    }

    /// Where the lyrics text is on screen.
    private var textRect: NSRect {
        guard let r = lyricsFrame else { return plateRect }
        let f = panel.frame
        return NSRect(x: f.minX + r.minX, y: f.maxY - r.maxY, width: r.width, height: r.height)
    }

    /// Catch the mouse only over the lyrics (over the whole plate while it shows); let it through
    /// to the windows below elsewhere.
    private func updateMousePassThrough() {
        let plateUp = hover.inside || Date() < plateUntil
        let target = plateUp ? plateRect : textRect
        let inside = panel.isVisible && target.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
        if hover.inside && !inside && !dragging { plateUntil = Date().addingTimeInterval(1.2) }
        let ignore = Prefs.locked || (!dragging && !inside)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
        let hovering = !Prefs.locked && (inside || dragging || ProcessInfo.processInfo.environment["ZL_DIAG_HOVER"] == "1")
        if hover.inside != hovering { hover.inside = hovering }
    }

    /// Puts the fixed-size canvas so its bottom centre (minus the shadow margin) is on the anchor.
    private func place() {
        let frame = NSRect(x: (anchor.x - canvas.width / 2).rounded(), y: (anchor.y - 30).rounded(),
                           width: canvas.width, height: canvas.height)
        if frame != panel.frame { panel.setFrame(frame, display: true) }
    }

    private func dragChanged() {
        let mouse = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (mouse, anchor); dragging = true }
        guard let start = dragStart else { return }
        anchor = NSPoint(x: start.anchor.x + mouse.x - start.mouse.x, y: start.anchor.y + mouse.y - start.mouse.y)
        place()
    }

    private func keepOnScreen() {
        let screens = NSScreen.screens.map(\.visibleFrame)
        if !screens.contains(where: { $0.insetBy(dx: -20, dy: -20).contains(anchor) }), let f = NSScreen.main?.visibleFrame {
            anchor = NSPoint(x: f.midX, y: f.minY + 90)
            place()
        }
    }

    func resetPosition() {
        let f = NSScreen.main?.visibleFrame ?? .zero
        anchor = NSPoint(x: f.midX, y: f.minY + 90)
        place()
    }
}
