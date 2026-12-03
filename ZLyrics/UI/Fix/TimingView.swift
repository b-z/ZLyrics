// ZLyrics · MPL-2.0

import SwiftUI

/// Lyrics a bit early or late: tap along with the next line, or slide the whole lyrics.
struct TimingView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @State private var syncTaps: [TimeInterval] = []
    @State private var originalOffset: TimeInterval?

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("歌词对时").font(.system(size: 18, weight: .bold))
                Text(model.track.map { String(localized: "\(model.displayTitle) · \($0.artist) · 只对这首歌") } ?? String(localized: "现在没有在播放"))
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }

            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                let next = model.nextIndex(after: model.currentIndex)
                VStack(spacing: 12) {
                    Text("① 听到这一句开始唱时，按一下空格").font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(next.flatMap { model.lyrics?.lines[$0].content } ?? "—")
                        .font(.system(size: 18, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
                    Button {
                        if let next { tap(next) }
                    } label: {
                        Text("就是现在 ␣").font(.system(size: 14, weight: .semibold)).frame(width: 200, height: 40)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .keyboardShortcut(KeyboardShortcut(.space, modifiers: []))
                    .disabled(next == nil)
                    Text(syncTaps.isEmpty ? String(localized: "自动算出偏差，可以连按几句取平均") : String(localized: "已按 \(syncTaps.count) 句，取平均"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(16)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("② 拖动，歌词整体前后移动").font(.system(size: 12)).foregroundStyle(.secondary)
                Slider(value: Binding(get: { model.offset }, set: { model.setOffset(($0 * 10).rounded() / 10) }), in: -5...5) {
                    EmptyView()
                } minimumValueLabel: { Text("延后").font(.system(size: 11)) } maximumValueLabel: { Text("提前").font(.system(size: 11)) }
                Text("当前 \(formatOffset(model.offset))").font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .frame(maxWidth: .infinity)
            }
            .padding(16)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))

            HStack {
                Spacer()
                Button("还原") {
                    syncTaps = []
                    model.setOffset(originalOffset ?? 0)
                }
                Button("完成") { NSApp.keyWindow?.close() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 440)
        .disabled(model.lyrics == nil)
        .onAppear { originalOffset = model.offset }
        .onChange(of: model.track?.id) { _, _ in syncTaps = []; originalOffset = model.offset }
    }

    private func tap(_ index: Int) {
        guard let lyrics = model.lyrics else { return }
        let raw = model.player.clock.position()
        syncTaps.append(lyrics.lines[index].position - raw)
        let average = syncTaps.suffix(4).reduce(0, +) / Double(min(syncTaps.count, 4))
        model.setOffset((average * 10).rounded() / 10)
    }
}
