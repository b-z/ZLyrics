// ZLyrics · MPL-2.0

import SwiftUI

/// Playback progress you can click or drag. While dragging, the bar and the time label follow the
/// finger and the player only seeks on release, so the position never jumps back mid-drag.
struct SeekBar: View {
    @EnvironmentObject var model: AppModel
    var tint: Color = .white
    var height: CGFloat = 4
    var showTimes = true

    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @State private var dragFraction: Double?
    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let duration = model.track?.duration ?? 0
            let playing = duration > 0 ? min(1, max(0, model.player.clock.position(at: context.date) / duration)) : 0
            let fraction = dragFraction ?? playing
            VStack(spacing: 6) {
                GeometryReader { geo in
                    let active = dragFraction != nil || hovering
                    ZStack(alignment: .leading) {
                        // Track and fill cut by one capsule: the fill's right end is straight.
                        ZStack(alignment: .leading) {
                            Rectangle().fill(tint.opacity(0.22))
                            Rectangle().fill(tint).frame(width: geo.size.width * fraction)
                        }
                        .clipShape(Capsule())
                        // The handle in the accent colour, so it stands out from the white fill.
                        Circle().fill(model.accent(accentHex, auto: autoAccent))
                            .overlay(Circle().stroke(.black.opacity(0.25), lineWidth: 0.5))
                            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                            .frame(width: height * 3, height: height * 3)
                            // Grow in place: scaling after the offset would also scale the offset.
                            .scaleEffect(active ? 1.15 : 1)
                            .offset(x: geo.size.width * fraction - height * 1.5)
                            .opacity(duration > 0 ? 1 : 0)
                    }
                    .frame(height: active ? height * 1.5 : height)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { hovering = $0 }
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            guard duration > 0 else { return }
                            dragFraction = min(1, max(0, g.location.x / geo.size.width))
                        }
                        .onEnded { g in
                            guard duration > 0 else { dragFraction = nil; return }
                            let f = min(1, max(0, g.location.x / geo.size.width))
                            model.player.seek(to: f * duration)
                            dragFraction = nil
                        })
                }
                .frame(height: 14)
                if showTimes {
                    HStack {
                        Text(formatTime(fraction * duration))
                        Spacer()
                        Text(duration > 0 ? formatTime(duration) : "--:--")
                    }
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.68))
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("播放进度")
        .accessibilityValue(formatTime(model.player.clock.position()))
    }
}
