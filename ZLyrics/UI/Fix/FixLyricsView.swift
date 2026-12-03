// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Prototype 05: pick another version, or fix the timing.
struct FixLyricsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @State private var syncTaps: [TimeInterval] = []
    @State private var originalOffset: TimeInterval?
    @State private var searchTitle = ""
    @State private var searchArtist = ""
    @FocusState private var typing: Bool

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            candidatesColumn
            timingColumn
        }
        .padding(24)
        .frame(width: 900, height: 600)
        .onAppear {
            originalOffset = model.offset
            fillSearchFields()
            if model.candidates.isEmpty { model.searchCandidates() }
        }
        .onChange(of: model.track?.id) { _, _ in fillSearchFields() }
    }

    // MARK: Versions

    private func fillSearchFields() {
        searchTitle = model.autoSearchInfo?.title ?? ""
        searchArtist = model.autoSearchInfo?.artist ?? ""
    }

    private var candidatesColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("歌词搜索").font(.system(size: 18, weight: .bold))
                if let t = model.track {
                    Text("\(model.displayTitle) · \(t.artist)\(t.duration.map { " · " + formatTime($0) } ?? "")")
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            HStack(spacing: 6) {
                TextField("歌名", text: $searchTitle)
                    .frame(maxWidth: .infinity)
                    .focused($typing)
                TextField("歌手", text: $searchArtist)
                    .frame(width: 130)
                    .focused($typing)
                Button("搜索") { model.searchCandidates(title: searchTitle, artist: searchArtist) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.searchingCandidates || searchTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 12))
            .onSubmit { model.searchCandidates(title: searchTitle, artist: searchArtist) }
            ScrollView {
                VStack(spacing: 8) {
                    if model.searchingCandidates && model.candidates.isEmpty {
                        ProgressView("正在搜索各个歌词源…").padding(.top, 40)
                    } else if model.candidates.isEmpty {
                        Text("没有找到候选。").foregroundStyle(.secondary).padding(.top, 40)
                    }
                    ForEach(Array(model.candidates.enumerated()), id: \.offset) { _, candidate in
                        candidateRow(candidate)
                    }
                }
            }
            HStack {
                Button("用原始歌名重新搜索") { fillSearchFields(); model.searchCandidates() }
                    .disabled(model.searchingCandidates)
                Spacer()
                Button(model.lyricsState == .disabled ? "恢复显示歌词" : "这首歌不显示歌词") {
                    if model.lyricsState == .disabled { model.reload() } else { model.markNoLyrics() }
                }
            }
            .buttonStyle(.link)
            .font(.system(size: 12))
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }

    private func candidateRow(_ c: Lyrics) -> some View {
        let inUse = model.lyrics === c
        let lengthNote: String? = {
            guard let l = c.length, l > 0 else { return nil }
            guard let d = model.track?.duration, d > 0 else { return "时长 \(formatTime(l))" }
            let diff = l - d
            return abs(diff) < 0.05 ? "时长 \(formatTime(l))" : String(format: "时长 %@ (%@%.1fs)", formatTime(l), diff > 0 ? "+" : "−", abs(diff))
        }()
        let firstLine = LyricsLanguage.sungLines(c).first?.content ?? ""
        return Button {
            model.choose(c)
        } label: {
            // Song first, then singer; where it came from matters least.
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(nonEmpty(c.idTags[.title]) ?? model.displayTitle)
                        .font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Text(inUse ? "正在使用" : "匹配 \(Int((min(1, c.quality) * 100).rounded()))%")
                        .font(.system(size: 12)).foregroundStyle(inUse ? accent : .secondary)
                }
                Text([nonEmpty(c.idTags[.artist]) ?? "未知歌手", nonEmpty(c.idTags[.album])].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundStyle(.primary.opacity(0.75)).lineLimit(1)
                Text(firstLine).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    .padding(.top, 2)
                HStack(spacing: 6) {
                    if c.hasWordTiming { tag("逐字") }
                    if c.translationTag != nil { tag("自带译文", highlight: true) }
                    if let lengthNote { tag(lengthNote) }
                    Spacer()
                    Text("来自 \(c.sourceName)").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
                .padding(.top, 2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(inUse ? accent.opacity(0.12) : Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(inUse ? accent : Color.primary.opacity(0.1), lineWidth: inUse ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func nonEmpty(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        return t
    }

    private func tag(_ text: String, highlight: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(highlight ? Color.teal.opacity(0.2) : Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
    }

    // MARK: Timing

    private var timingColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("时间对不准").font(.system(size: 18, weight: .bold))
                Text("两种方式，任选其一").font(.system(size: 12)).foregroundStyle(.secondary)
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
                    // Not while typing in the search fields, or spaces would tap instead.
                    .keyboardShortcut(typing ? nil : KeyboardShortcut(.space, modifiers: []))
                    .disabled(next == nil)
                    Text(syncTaps.isEmpty ? "自动算出偏差，可以连按几句取平均" : "已按 \(syncTaps.count) 句，取平均")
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

            Spacer()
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
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
        .disabled(model.lyrics == nil)
    }

    private func tap(_ index: Int) {
        guard let lyrics = model.lyrics else { return }
        let raw = model.player.clock.position()
        syncTaps.append(lyrics.lines[index].position - raw)
        let average = syncTaps.suffix(4).reduce(0, +) / Double(min(syncTaps.count, 4))
        model.setOffset((average * 10).rounded() / 10)
    }
}
