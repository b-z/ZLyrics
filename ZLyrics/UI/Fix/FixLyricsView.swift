// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// Search for another copy of the lyrics: candidates on the left (with a score), the one clicked
/// previewed on the right, and used only when asked. Timing has its own window (TimingView).
struct FixLyricsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @State private var selected: ObjectIdentifier?
    @State private var searchTitle = ""
    @State private var searchArtist = ""
    @State private var showUnrelated = false
    @FocusState private var typing: Bool

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            candidatesColumn.frame(width: 420)
            previewColumn
        }
        .padding(24)
        .frame(width: 940, height: 620)
        .onAppear {
            fillSearchFields()
            if model.candidates.isEmpty { model.searchCandidates() }
        }
        .onChange(of: model.track?.id) { _, _ in fillSearchFields(); selected = nil }
    }

    /// The candidate shown on the right: the clicked one, else the one in use, else the best.
    private var previewed: Lyrics? {
        model.candidates.first { ObjectIdentifier($0) == selected }
            ?? model.candidates.first { $0 === model.lyrics }
            ?? model.candidates.first { !score($0).unrelated }
    }

    /// Candidates whose title or singer fits, and the rest (folded away below them).
    private var splitCandidates: (related: [Lyrics], unrelated: [Lyrics]) {
        var related: [Lyrics] = [], unrelated: [Lyrics] = []
        for c in model.candidates {
            if score(c).unrelated && model.lyrics !== c { unrelated.append(c) } else { related.append(c) }
        }
        return (related, unrelated)
    }

    private func score(_ c: Lyrics) -> CandidateScore {
        CandidateScore(title: nonEmpty(c.idTags[.title]), artist: nonEmpty(c.idTags[.artist]), length: c.length,
                       wantTitle: model.autoSearchInfo?.title ?? model.displayTitle,
                       wantArtist: model.autoSearchInfo?.artist ?? model.track?.artist ?? "",
                       wantLength: model.track?.duration,
                       wordTiming: c.hasWordTiming, translation: c.translationTag != nil,
                       interleavedRomanization: c.interleavesRomanization)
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
                    let split = splitCandidates
                    if split.related.isEmpty && !split.unrelated.isEmpty && !model.searchingCandidates {
                        Text("没找到这首歌的歌词。可以换个写法再搜，比如原文歌名，或者只填歌名。")
                            .font(.system(size: 13)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                    ForEach(Array(split.related.enumerated()), id: \.offset) { _, candidate in
                        candidateRow(candidate)
                    }
                    if !split.unrelated.isEmpty {
                        Button {
                            showUnrelated.toggle()
                        } label: {
                            Label(String(localized: "另有 \(split.unrelated.count) 个结果，歌名和歌手都对不上"),
                                  systemImage: showUnrelated ? "chevron.down" : "chevron.right")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.link)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                        if showUnrelated {
                            ForEach(Array(split.unrelated.enumerated()), id: \.offset) { _, candidate in
                                candidateRow(candidate).opacity(0.7)
                            }
                        }
                    }
                }
            }
            HStack {
                Button("用原始歌名重新搜索") { fillSearchFields(); model.searchCandidates() }
                    .disabled(model.searchingCandidates)
                Spacer()
                Button(model.lyricsState == .disabled ? String(localized: "恢复显示这首歌的歌词") : String(localized: "以后播放这首歌时不显示歌词")) {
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
            guard let d = model.track?.duration, d > 0 else { return String(localized: "时长 \(formatTime(l))") }
            let diff = l - d
            return abs(diff) < 0.05 ? String(localized: "时长 \(formatTime(l))") : String(format: String(localized: "时长 %@ (%@%.1fs)"), formatTime(l), diff > 0 ? "+" : "−", abs(diff))
        }()
        let firstLine = LyricsLanguage.sungLines(c).first?.content ?? ""
        let isPreviewed = previewed === c
        let sc = score(c)
        return Group {
            // Song first, then singer; where it came from matters least.
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(nonEmpty(c.idTags[.title]) ?? model.displayTitle)
                        .font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Spacer()
                    if inUse {
                        Text("正在使用").font(.system(size: 11, weight: .medium)).foregroundStyle(accent)
                    }
                    ScoreBadge(score: sc.total, accent: accent).help(sc.explanation)
                }
                Text([nonEmpty(c.idTags[.artist]) ?? String(localized: "未知歌手"), nonEmpty(c.idTags[.album])].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundStyle(.primary.opacity(0.75)).lineLimit(1)
                Text(firstLine).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    .padding(.top, 2)
                HStack(spacing: 6) {
                    if c.hasWordTiming { tag(String(localized: "逐字")) }
                    if c.translationTag != nil { tag(String(localized: "自带译文"), highlight: true) }
                    if let lengthNote { tag(lengthNote) }
                    Spacer()
                    Text("来自 \(c.sourceName)").font(.system(size: 11)).foregroundStyle(.tertiary)
                    if !inUse {
                        Button("使用此歌词") { model.choose(c) }
                            .controlSize(.small)
                            .pointerStyle(.link)
                    }
                }
                .padding(.top, 2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isPreviewed ? accent.opacity(0.12) : Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isPreviewed ? accent : Color.primary.opacity(0.1), lineWidth: isPreviewed ? 2 : 1))
            .contentShape(Rectangle())
        }
        .simultaneousGesture(TapGesture().onEnded { selected = ObjectIdentifier(c) })
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.choose(c) })
        .help("单击预览，双击直接使用")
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

    // MARK: Preview

    @ViewBuilder
    private var previewColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let c = previewed {
                let inUse = model.lyrics === c
                let sc = score(c)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(nonEmpty(c.idTags[.title]) ?? model.displayTitle).font(.system(size: 18, weight: .bold)).lineLimit(1)
                        Text([nonEmpty(c.idTags[.artist]), nonEmpty(c.idTags[.album]), String(localized: "来自 \(c.sourceName)")].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button(inUse ? String(localized: "正在使用") : String(localized: "使用此歌词")) { model.choose(c) }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .disabled(inUse)
                }
                HStack(spacing: 10) {
                    ForEach(sc.parts, id: \.label) { part in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(part.label).font(.system(size: 10)).foregroundStyle(.secondary)
                            // A penalty has no maximum: just the deduction, in orange.
                            Text(part.max == 0 ? "\(part.points)" : "\(part.points)/\(part.max)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(part.max == 0 ? Color.orange : part.points == part.max ? accent : part.points == 0 ? Color.secondary : Color.primary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("评分").font(.system(size: 10)).foregroundStyle(.secondary)
                        Text("\(sc.total)").font(.system(size: 12, weight: .bold).monospacedDigit())
                    }
                }
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                // Follows the song: the line being sung in this copy (its own offset applied) is
                // highlighted and kept in view.
                let locale = LyricsLanguage.textLocale(language: LyricsLanguage.detect(c), lyrics: c, cantonese: model.isCantonese)
                TimelineView(.periodic(from: .now, by: 0.25)) { context in
                    let current = sungLine(in: c, at: context.date)
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 9) {
                                ForEach(Array(c.lines.enumerated()), id: \.offset) { index, line in
                                    let text = line.content.trimmingCharacters(in: .whitespaces)
                                    if line.enabled && !text.isEmpty {
                                        previewRow(line, text: text, current: index == current).id(index)
                                    }
                                }
                            }
                            .textSelection(.enabled)
                            .textLocale(locale)
                            .padding(.vertical, 4)
                        }
                        .onAppear { if let current { proxy.scrollTo(current, anchor: UnitPoint(x: 0, y: 0.35)) } }
                        .onChange(of: current) { _, i in
                            guard let i else { return }
                            withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(i, anchor: UnitPoint(x: 0, y: 0.35)) }
                        }
                    }
                }
                .id(ObjectIdentifier(c))
            } else {
                Spacer()
                Text(model.searchingCandidates ? String(localized: "正在搜索…") : String(localized: "点左边的一份歌词，在这里预览")).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }
    /// The line of `c` being sung now (the last non-empty one at or before the position), or nil
    /// before the song has started.
    private func sungLine(in c: Lyrics, at date: Date) -> Int? {
        guard model.track != nil else { return nil }
        let position = model.player.clock.position(at: date) + c.timeDelay
        guard position > 0.5, var i = c.lineIndex(at: position) else { return nil }
        while i >= 0 {
            let line = c.lines[i]
            if line.enabled && !line.content.trimmingCharacters(in: .whitespaces).isEmpty { return i }
            i -= 1
        }
        return nil
    }

    private func previewRow(_ line: LyricsLine, text: String, current: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(formatTime(line.position)).font(.system(size: 10).monospacedDigit())
                .foregroundStyle(current ? AnyShapeStyle(accent) : AnyShapeStyle(.tertiary)).frame(width: 34, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(.system(size: 13, weight: current ? .semibold : .regular))
                    .foregroundStyle(current ? AnyShapeStyle(accent) : AnyShapeStyle(.primary))
                if let tr = AppModel.translationText(line) {
                    Text(tr).font(.system(size: 12)).foregroundStyle(.secondary)
                        .textLocale(LyricsLanguage.translationLocale)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3).padding(.horizontal, 6)
        .background(current ? accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// The score as a small coloured number: green-ish when it fits well.
private struct ScoreBadge: View {
    let score: Int
    let accent: Color

    var body: some View {
        Text("\(score)")
            .font(.system(size: 12, weight: .bold).monospacedDigit())
            .foregroundStyle(score >= 80 ? Color.white : .primary)
            .padding(.horizontal, 7).frame(height: 20)
            .background(score >= 80 ? accent : Color.primary.opacity(score >= 55 ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel("评分 \(score)")
    }
}
