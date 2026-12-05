// ZLyrics · MPL-2.0

import SwiftUI
import AppKit
import LyricsService

extension View {
    /// Draws Han characters in the forms of this locale (nil: the system's choice).
    func textLocale(_ locale: Locale?) -> some View {
        environment(\.locale, locale ?? .autoupdatingCurrent)
    }
}

/// What to write above the characters.
enum RubyKind {
    /// Japanese readings, small and tight above the kanji.
    case furigana
    /// Cantonese romanisation above every character; characters spread out to make room.
    case jyutping
    /// Mandarin pinyin above every character, laid out like jyutping.
    case pinyin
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
    /// Overrides the user's highlight setting (diagnostic samples).
    var mode: HighlightMode? = nil
    @AppStorage(PrefKey.highlight) private var highlightRaw = HighlightMode.karaoke.rawValue
    @AppStorage(PrefKey.lyricFont) private var familyRaw = LyricFontFamily.sans.rawValue
    @Environment(\.locale) private var locale

    private func spec(_ size: CGFloat, _ weight: Font.Weight) -> LyricFontSpec {
        LyricFontSpec(size: size, weight: weight, family: LyricFontFamily(rawValue: familyRaw) ?? .sans,
                      language: locale.identifier.isEmpty ? nil : locale.identifier)
    }

    private var segments: [(text: String, ruby: String?)] {
        switch ruby {
        case .furigana: return Reading.segments(line)
        case .jyutping: return Jyutping.segments(line.content)
        case .pinyin: return Pinyin.segments(line.content)
        case nil: return [(line.content, nil)]
        }
    }

    var body: some View {
        let segments = self.segments
        let lead = leadingSpaces
        if segments.count == 1 && segments[0].1 == nil {
            colored(String(line.content.dropFirst(lead)), from: lead, wraps: true)
                .font(spec(size, weight).font)
        } else if ruby == .jyutping || ruby == .pinyin {
            // Romanisation is wider than its character: give each character the room it needs.
            // Rows wrap when the line is wider than the space offered (the lyrics page).
            FlowLayout(spacing: size * 0.08, rowSpacing: size * 0.25) {
                ForEach(Array(pieces(segments).enumerated()), id: \.offset) { _, item in
                    VStack(spacing: size * 0.04) {
                        Text(item.ruby ?? " ")
                            .font(spec(size * 0.36, .medium).font)
                            .foregroundStyle(base.opacity(item.ruby == nil ? 0 : 0.85))
                        colored(item.text, from: item.start, wraps: false)
                            .font(spec(size, weight).font)
                    }
                    .fixedSize()
                }
            }
        } else {
            // Furigana sits above its base without widening it (it may overhang the neighbours),
            // so the line keeps its normal spacing.
            FlowLayout(spacing: 0, rowSpacing: size * 0.42) {
                ForEach(Array(pieces(segments).enumerated()), id: \.offset) { _, item in
                    colored(item.text, from: item.start, wraps: false)
                        .font(spec(size, weight).font)
                        .fixedSize()
                        .overlay(alignment: .top) {
                            if let ruby = item.ruby {
                                Text(ruby)
                                    .font(spec(size * 0.42, .medium).font)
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

    /// Segments cut into the pieces a wrapped line may break between: a word with its reading
    /// stays whole, plain text breaks after each East Asian character or Latin word.
    private func pieces(_ segments: [(text: String, ruby: String?)]) -> [(text: String, ruby: String?, start: Int)] {
        var result: [(text: String, ruby: String?, start: Int)] = []
        for seg in segmentStarts(segments) {
            if seg.ruby != nil { result.append(seg); continue }
            var piece = ""
            var pieceStart = seg.start
            var offset = seg.start
            for c in seg.text {
                let breaksAfter = !(c.isASCII && (c.isLetter || c.isNumber || c.isPunctuation))
                piece.append(c)
                offset += 1
                if breaksAfter {
                    result.append((piece, nil, pieceStart))
                    piece = ""
                    pieceStart = offset
                }
            }
            if !piece.isEmpty { result.append((piece, nil, pieceStart)) }
        }
        return result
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
    /// `wraps`: the text may break into several rows, so the fill follows each row.
    @ViewBuilder
    private func colored(_ text: String, from start: Int, wraps: Bool) -> some View {
        let plain = Text(text).foregroundColor(base)
        if let sung {
            if (mode ?? HighlightMode(rawValue: highlightRaw)) == .line {
                Text(text).foregroundColor(accent)
            } else {
                let local = sung - Double(start)
                if local <= 0 {
                    plain
                } else if local >= Double(text.count) {
                    Text(text).foregroundColor(accent)
                } else if wraps {
                    plain.overlay {
                        Text(text).foregroundColor(accent)
                            .mask {
                                GeometryReader { geo in
                                    KaraokeMask(rows: TextWidths.rowFills(text, characters: local, width: geo.size.width, font: spec(size, weight)))
                                }
                            }
                    }
                } else {
                    plain.overlay(alignment: .leading) {
                        Text(text).foregroundColor(accent)
                            .fixedSize()
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: TextWidths.prefix(text, characters: local, font: spec(size, weight)))
                            }
                    }
                }
            }
        } else {
            plain
        }
    }
}

/// Fills each row of wrapped text up to its sung width (rows split the height evenly).
private struct KaraokeMask: View {
    let rows: [CGFloat]

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height / CGFloat(max(rows.count, 1))
            Path { p in
                for (i, w) in rows.enumerated() where w > 0 {
                    p.addRect(CGRect(x: 0, y: CGFloat(i) * h, width: w, height: h))
                }
            }
        }
    }
}

/// Lays children left to right and starts a new row when the next one would not fit.
/// Offered no width (the desktop lyrics), it keeps one row.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + rowSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                // Bottom-align so mixed heights share a baseline-ish line.
                subviews[i].place(at: CGPoint(x: x, y: y + row.height - size.height), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        let limit = (width ?? .infinity).isFinite ? width! : .infinity
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if !current.items.isEmpty && needed > limit + 0.5 {
                rows.append(current)
                current = ([i], size.width, size.height)
            } else {
                current = (current.items + [i], needed, max(current.height, size.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

/// Measures how wide the first n characters of a string are in the lyric font, so the karaoke
/// fill can end at a fractional character. Cached per string, size and weight.
@MainActor
enum TextWidths {
    private static var cache: [String: [CGFloat]] = [:]

    /// Width of the first `characters` characters (fractional: part of the next one).
    static func prefix(_ text: String, characters: Double, font: LyricFontSpec) -> CGFloat {
        let edges = cumulative(text, font: font)
        let whole = max(0, min(edges.count - 1, Int(characters)))
        guard whole < edges.count - 1 else { return edges.last ?? 0 }
        let fraction = CGFloat(characters - Double(whole))
        return edges[whole] + (edges[whole + 1] - edges[whole]) * fraction
    }

    /// For text wrapped to `width`: how far the fill reaches in each row after `characters` are sung.
    static func rowFills(_ text: String, characters: Double, width: CGFloat, font spec: LyricFontSpec) -> [CGFloat] {
        guard width > 0 else { return [] }
        let key = "\(spec.key)|\(width)|\(text)"
        let rows: [(start: Int, edges: [CGFloat])]
        if let hit = rowCache[key] {
            rows = hit
        } else {
            let attributed = NSAttributedString(string: text, attributes: [.font: spec.nsFont])
            let setter = CTFramesetterCreateWithAttributedString(attributed)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0),
                                                 CGPath(rect: CGRect(x: 0, y: 0, width: width + 1, height: 100_000), transform: nil), nil)
            let ns = text as NSString
            // UTF-16 offset of each character start, to map row ranges back to characters.
            var starts: [Int] = []
            var u = 0
            for ch in text { starts.append(u); u += String(ch).utf16.count }
            var built: [(Int, [CGFloat])] = []
            for case let line as CTLine in (CTFrameGetLines(frame) as NSArray) {
                let range = CTLineGetStringRange(line)
                let first = starts.firstIndex { $0 >= range.location } ?? starts.count
                let last = starts.lastIndex { $0 < range.location + range.length }.map { $0 + 1 } ?? first
                var edges: [CGFloat] = [0]
                for k in first..<max(first, last) {
                    let end = k + 1 < starts.count ? starts[k + 1] : ns.length
                    edges.append(CTLineGetOffsetForStringIndex(line, end, nil))
                }
                built.append((first, edges))
            }
            rows = built.map { (start: $0.0, edges: $0.1) }
            if rowCache.count > 200 { rowCache.removeAll() }
            rowCache[key] = rows
        }
        return rows.map { row in
            let local = characters - Double(row.start)
            let count = row.edges.count - 1
            if local <= 0 { return 0 }
            if local >= Double(count) { return width + 2 }
            let whole = Int(local)
            return row.edges[whole] + (row.edges[whole + 1] - row.edges[whole]) * CGFloat(local - Double(whole))
        }
    }

    private static var rowCache: [String: [(start: Int, edges: [CGFloat])]] = [:]

    /// Edge positions: 0, width of 1 character, of 2 characters, …, of the whole string.
    private static func cumulative(_ text: String, font spec: LyricFontSpec) -> [CGFloat] {
        let key = "\(spec.key)|\(text)"
        if let hit = cache[key] { return hit }
        let attributed = NSAttributedString(string: text, attributes: [.font: spec.nsFont])
        let line = CTLineCreateWithAttributedString(attributed)
        let ns = text as NSString
        var edges: [CGFloat] = [0]
        var utf16 = 0
        for ch in text {
            utf16 += String(ch).utf16.count
            edges.append(CTLineGetOffsetForStringIndex(line, min(utf16, ns.length), nil))
        }
        if cache.count > 5000 { cache.removeAll() }
        cache[key] = edges
        return edges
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
        .handCursor()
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
        .handCursor()
    }
}

/// A text link: underlined under the mouse, with the pointing-hand cursor.
struct LinkButton: View {
    let title: String
    var symbol: String? = nil
    var color: Color = .white.opacity(0.75)
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol) }
                Text(title).underline(hovering)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(hovering ? .white : color)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .handCursor()
        .onHover { hovering = $0 }
    }
}

extension View {
    /// The pointing-hand cursor over a control. Also in the desktop lyrics panel, which never
    /// becomes key, so AppKit's cursor rects (and `pointerStyle` alone) don't apply there.
    func handCursor() -> some View { modifier(HandCursor()) }
}

/// Lets this app set the cursor while another app is active: the desktop lyrics are hovered while
/// the player or the browser is in front, and macOS ignores cursor changes from background apps.
/// A WindowServer connection property (private, used by many utilities); harmless if missing.
func enableBackgroundCursor() {
    typealias DefaultConnection = @convention(c) () -> Int32
    typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    guard let handle = dlopen(nil, RTLD_NOW),
          let connect = dlsym(handle, "_CGSDefaultConnection"),
          let set = dlsym(handle, "CGSSetConnectionProperty") else { return }
    let connection = unsafeBitCast(connect, to: DefaultConnection.self)()
    _ = unsafeBitCast(set, to: SetProperty.self)(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
}

private struct HandCursor: ViewModifier {
    @State private var inside = false

    func body(content: Content) -> some View {
        content
            .pointerStyle(.link)
            .onHover { over in
                if over, !inside { NSCursor.pointingHand.push(); inside = true }
                else if !over, inside { NSCursor.pop(); inside = false }
            }
            .onDisappear { if inside { NSCursor.pop(); inside = false } }
    }
}

func formatTime(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.down)))
    return String(format: "%d:%02d", s / 60, s % 60)
}

func formatOffset(_ t: TimeInterval) -> String {
    String(format: "%@%.1fs", t >= 0 ? "+" : "−", abs(t))
}
