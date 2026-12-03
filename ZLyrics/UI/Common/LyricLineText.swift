// ZLyrics · MPL-2.0

import SwiftUI
import LyricsService

/// One lyric line with karaoke progress (sung part in the accent colour) and optional furigana.
struct LyricLineText: View {
    let line: LyricsLine
    /// Characters sung so far; nil = not the current line (all in `base`).
    let sung: Double?
    let size: CGFloat
    var weight: Font.Weight = .semibold
    var accent: Color
    var base: Color = .white
    var showRuby = false

    var body: some View {
        let segments = showRuby ? Reading.segments(line) : [(line.content, nil)]
        let lead = leadingSpaces
        if segments.count == 1 && segments[0].1 == nil {
            colored(String(line.content.dropFirst(lead)), from: lead)
                .font(.system(size: size, weight: weight))
        } else {
            // Ruby sits above its base without widening it (it may overhang the neighbours),
            // so the line keeps its normal spacing.
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                ForEach(Array(segmentStarts(segments).enumerated()), id: \.offset) { _, item in
                    colored(item.text, from: item.start)
                        .font(.system(size: size, weight: weight))
                        .fixedSize()
                        .overlay(alignment: .top) {
                            if let ruby = item.ruby {
                                Text(ruby)
                                    .font(.system(size: size * 0.42, weight: .medium))
                                    .foregroundStyle(base.opacity(0.85))
                                    .fixedSize()
                                    .offset(y: -size * 0.5)
                            }
                        }
                }
            }
            .padding(.top, size * 0.42)
        }
    }

    private var leadingSpaces: Int {
        line.content.prefix { $0 == " " || $0 == "\u{3000}" }.count
    }

    private func segmentStarts(_ segments: [(text: String, ruby: String?)]) -> [(text: String, ruby: String?, start: Int)] {
        var start = 0
        var result: [(text: String, ruby: String?, start: Int)] = []
        for seg in segments {
            var text = seg.text
            var s = start
            if result.isEmpty {
                // Drop leading spaces of the line.
                let lead = text.prefix { $0 == " " || $0 == "\u{3000}" }.count
                text = String(text.dropFirst(lead))
                s += lead
            }
            if !text.isEmpty { result.append((text, seg.ruby, s)) }
            start += seg.text.count
        }
        return result
    }

    /// `text` begins at character `start` of the line.
    private func colored(_ text: String, from start: Int) -> Text {
        guard let sung else { return Text(text).foregroundColor(base) }
        let local = sung - Double(start)
        let count = text.count
        if local <= 0 { return Text(text).foregroundColor(base) }
        if local >= Double(count) { return Text(text).foregroundColor(accent) }
        let whole = Int(local)
        let chars = Array(text)
        let done = String(chars[..<whole])
        let partial = String(chars[whole])
        let rest = String(chars[(whole + 1)...])
        let mix = local - Double(whole)
        return Text(done).foregroundColor(accent)
            + Text(partial).foregroundColor(mix > 0.5 ? accent : base)
            + Text(rest).foregroundColor(base)
    }
}

/// Plain SF Symbol button that meets the 44pt target size.
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 16
    var filled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .frame(width: 36, height: 36)
                .background(filled ? Color.white.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Small rounded text button used on dark glass.
struct PillButton: View {
    let title: String
    var active = false
    var accent: Color = Color(hex: "#F2B66D")
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(active ? accent.opacity(0.22) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(active ? accent : .white)
        }
        .buttonStyle(.plain)
    }
}

func formatTime(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.down)))
    return String(format: "%d:%02d", s / 60, s % 60)
}

func formatOffset(_ t: TimeInterval) -> String {
    String(format: "%@%.1fs", t >= 0 ? "+" : "−", abs(t))
}
