// ZLyrics · MPL-2.0

import SwiftUI
import AppKit
import LyricsService

/// What to write above the characters.
enum RubyKind {
    /// Japanese readings, small and tight above the kanji.
    case furigana
    /// Cantonese romanisation above every character; characters spread out to make room.
    case jyutping
}

/// One lyric line with karaoke progress (sung part in the accent colour) and optional ruby.
struct LyricLineText: View {
    let line: LyricsLine
    /// Characters sung so far; nil = not the current line (all in `base`).
    let sung: Double?
    let size: CGFloat
    var weight: Font.Weight = .semibold
    var accent: Color
    var base: Color = .white
    var ruby: RubyKind? = nil
    @AppStorage(PrefKey.highlight) private var highlightRaw = HighlightMode.karaoke.rawValue

    private var segments: [(text: String, ruby: String?)] {
        switch ruby {
        case .furigana: return Reading.segments(line)
        case .jyutping: return Jyutping.segments(line.content)
        case nil: return [(line.content, nil)]
        }
    }

    var body: some View {
        let segments = self.segments
        let lead = leadingSpaces
        if segments.count == 1 && segments[0].1 == nil {
            colored(String(line.content.dropFirst(lead)), from: lead)
                .font(.system(size: size, weight: weight))
        } else {
            if ruby == .jyutping {
                // Romanisation is wider than its character: give each character the room it needs.
                HStack(alignment: .lastTextBaseline, spacing: size * 0.08) {
                    ForEach(Array(segmentStarts(segments).enumerated()), id: \.offset) { _, item in
                        VStack(spacing: size * 0.04) {
                            Text(item.ruby ?? " ")
                                .font(.system(size: size * 0.36, weight: .medium))
                                .foregroundStyle(base.opacity(item.ruby == nil ? 0 : 0.85))
                            colored(item.text, from: item.start)
                                .font(.system(size: size, weight: weight))
                        }
                        .fixedSize()
                    }
                }
            } else {
                // Furigana sits above its base without widening it (it may overhang the neighbours),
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

    /// `text` begins at character `start` of the line. Base colour underneath, the accent colour
    /// on top clipped to the sung width, so the fill can stop partway through a character.
    @ViewBuilder
    private func colored(_ text: String, from start: Int) -> some View {
        let plain = Text(text).foregroundColor(base)
        if let sung {
            if HighlightMode(rawValue: highlightRaw) == .line {
                Text(text).foregroundColor(accent)
            } else {
                let local = sung - Double(start)
                if local <= 0 {
                    plain
                } else if local >= Double(text.count) {
                    Text(text).foregroundColor(accent)
                } else {
                    plain.overlay(alignment: .leading) {
                        Text(text).foregroundColor(accent)
                            .fixedSize()
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: TextWidths.prefix(text, characters: local, size: size, weight: weight))
                            }
                    }
                }
            }
        } else {
            plain
        }
    }
}

/// Measures how wide the first n characters of a string are in the system font, so the karaoke
/// fill can end at a fractional character. Cached per string, size and weight.
@MainActor
enum TextWidths {
    private static var cache: [String: [CGFloat]] = [:]

    /// Width of the first `characters` characters (fractional: part of the next one).
    static func prefix(_ text: String, characters: Double, size: CGFloat, weight: Font.Weight) -> CGFloat {
        let edges = cumulative(text, size: size, weight: weight)
        let whole = max(0, min(edges.count - 1, Int(characters)))
        guard whole < edges.count - 1 else { return edges.last ?? 0 }
        let fraction = CGFloat(characters - Double(whole))
        return edges[whole] + (edges[whole + 1] - edges[whole]) * fraction
    }

    /// Edge positions: 0, width of 1 character, of 2 characters, …, of the whole string.
    private static func cumulative(_ text: String, size: CGFloat, weight: Font.Weight) -> [CGFloat] {
        let key = "\(size)|\(weight)|\(text)"
        if let hit = cache[key] { return hit }
        let font = NSFont.systemFont(ofSize: size, weight: nsWeight(weight))
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        let line = CTLineCreateWithAttributedString(attributed)
        let ns = text as NSString
        var edges: [CGFloat] = [0]
        var utf16 = 0
        for ch in text {
            utf16 += String(ch).utf16.count
            edges.append(CTLineGetOffsetForStringIndex(line, min(utf16, ns.length), nil))
        }
        if cache.count > 500 { cache.removeAll() }
        cache[key] = edges
        return edges
    }

    private static func nsWeight(_ w: Font.Weight) -> NSFont.Weight {
        switch w {
        case .bold: return .bold
        case .semibold: return .semibold
        case .medium: return .medium
        case .heavy: return .heavy
        case .light: return .light
        default: return .regular
        }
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
