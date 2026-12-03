// Renders app icon concepts side by side (with small previews) to docs/design/icon-concepts.jpg.
// Run: swift scripts/icon-concepts.swift
import SwiftUI
import AppKit

let accent = Color(red: 0.949, green: 0.714, blue: 0.427)
let teal = Color(red: 0.56, green: 0.83, blue: 0.78)
let ink = LinearGradient(colors: [Color(red: 0.17, green: 0.19, blue: 0.25), Color(red: 0.06, green: 0.07, blue: 0.10)], startPoint: .top, endPoint: .bottom)

/// macOS icon body: 824/1024 of the canvas, continuous corners.
struct IconBody<Fill: ShapeStyle, Content: View>: View {
    let fill: Fill
    @ViewBuilder let content: (CGFloat) -> Content
    var body: some View {
        GeometryReader { g in
            let s = g.size.width
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.225 * 0.805, style: .continuous).fill(fill)
                    .shadow(color: .black.opacity(0.25), radius: s * 0.02, y: s * 0.01)
                content(s * 0.805)
            }
            .frame(width: s * 0.805, height: s * 0.805)
            .position(x: s / 2, y: s / 2)
        }
    }
}

func bar(_ w: CGFloat, _ h: CGFloat, _ c: Color) -> some View { Capsule().fill(c).frame(width: w, height: h) }

// 1. Current: two lyric lines, the first half sung.
struct LinesIcon: View {
    var body: some View {
        IconBody(fill: ink) { s in
            VStack(spacing: s * 0.08) {
                HStack(spacing: s * 0.025) { bar(s * 0.36, s * 0.1, accent); bar(s * 0.26, s * 0.1, .white) }
                bar(s * 0.42, s * 0.055, .white.opacity(0.55))
            }
        }
    }
}

// 2. A big eighth note whose stem rests on a sung lyric line.
struct NoteLineIcon: View {
    var body: some View {
        IconBody(fill: ink) { s in
            ZStack {
                Image(systemName: "music.note").font(.system(size: s * 0.5, weight: .bold)).foregroundStyle(accent)
                    .offset(x: -s * 0.04, y: -s * 0.1)
                VStack(spacing: s * 0.05) {
                    HStack(spacing: s * 0.02) { bar(s * 0.3, s * 0.07, accent); bar(s * 0.3, s * 0.07, .white) }
                    bar(s * 0.38, s * 0.045, .white.opacity(0.5))
                }
                .offset(y: s * 0.27)
            }
        }
    }
}

// 3. A speech bubble (words) holding a note (music): lyrics.
struct BubbleIcon: View {
    var body: some View {
        IconBody(fill: LinearGradient(colors: [Color(red: 1.0, green: 0.78, blue: 0.5), Color(red: 0.93, green: 0.45, blue: 0.38)], startPoint: .topLeading, endPoint: .bottomTrailing)) { s in
            ZStack {
                Image(systemName: "bubble.left.fill").font(.system(size: s * 0.62)).foregroundStyle(.white)
                Image(systemName: "music.note").font(.system(size: s * 0.3, weight: .bold)).foregroundStyle(Color(red: 0.93, green: 0.45, blue: 0.38))
                    .offset(y: -s * 0.03)
            }
        }
    }
}

// 4. A double note filled halfway like karaoke.
struct KaraokeNoteIcon: View {
    var body: some View {
        IconBody(fill: ink) { s in
            let note = Image(systemName: "music.note.list").font(.system(size: s * 0.52, weight: .bold))
            ZStack {
                note.foregroundStyle(.white)
                note.foregroundStyle(teal).mask(alignment: .leading) { Rectangle().frame(width: s * 0.36) }
            }
            .frame(width: s, height: s)
        }
    }
}

// 5. A record with a lyric subtitle across it.
struct RecordIcon: View {
    var body: some View {
        IconBody(fill: LinearGradient(colors: [Color(red: 0.2, green: 0.24, blue: 0.4), Color(red: 0.08, green: 0.09, blue: 0.16)], startPoint: .top, endPoint: .bottom)) { s in
            ZStack {
                Circle().fill(Color(white: 0.06)).frame(width: s * 0.72)
                ForEach(0..<4, id: \.self) { k in
                    Circle().stroke(.white.opacity(0.08), lineWidth: s * 0.006).frame(width: s * (0.66 - CGFloat(k) * 0.09))
                }
                Circle().fill(accent).frame(width: s * 0.2)
                Circle().fill(Color(white: 0.06)).frame(width: s * 0.03)
                RoundedRectangle(cornerRadius: s * 0.04).fill(.black.opacity(0.55)).frame(width: s * 0.8, height: s * 0.17)
                    .overlay(HStack(spacing: s * 0.02) { bar(s * 0.3, s * 0.06, accent); bar(s * 0.3, s * 0.06, .white) })
                    .offset(y: s * 0.27)
            }
        }
    }
}

// 6. Light paper: staff lines that turn into lyric lines, a note on the staff.
struct StaffIcon: View {
    var body: some View {
        IconBody(fill: LinearGradient(colors: [Color(white: 0.99), Color(red: 0.94, green: 0.93, blue: 0.9)], startPoint: .top, endPoint: .bottom)) { s in
            ZStack {
                VStack(spacing: s * 0.075) {
                    ForEach(0..<4, id: \.self) { _ in Rectangle().fill(Color(white: 0.75)).frame(width: s * 0.7, height: s * 0.012) }
                }
                .offset(y: -s * 0.12)
                Image(systemName: "music.quarternote.3").font(.system(size: s * 0.34, weight: .semibold))
                    .foregroundStyle(Color(red: 0.2, green: 0.22, blue: 0.3))
                    .offset(x: -s * 0.05, y: -s * 0.12)
                VStack(spacing: s * 0.045) {
                    HStack(spacing: s * 0.02) { bar(s * 0.3, s * 0.07, Color(red: 0.93, green: 0.5, blue: 0.3)); bar(s * 0.3, s * 0.07, Color(white: 0.3)) }
                    bar(s * 0.4, s * 0.04, Color(white: 0.6))
                }
                .offset(y: s * 0.26)
            }
        }
    }
}

let concepts: [(String, String, AnyView)] = [
    ("1 歌词条（现在）", "两行歌词，前一行唱到一半", AnyView(LinesIcon())),
    ("2 音符 + 歌词", "大八分音符，下面是唱到一半的歌词", AnyView(NoteLineIcon())),
    ("3 对话气泡", "气泡里一个音符：会说话的音乐", AnyView(BubbleIcon())),
    ("4 卡拉 OK 音符", "音符本身被填色到一半", AnyView(KaraokeNoteIcon())),
    ("5 唱片 + 字幕", "黑胶唱片上压一条歌词字幕", AnyView(RecordIcon())),
    ("6 五线谱", "浅色纸面，五线谱上的音符，下面是歌词", AnyView(StaffIcon())),
]

let sheet = HStack(alignment: .top, spacing: 28) {
    ForEach(Array(concepts.enumerated()), id: \.offset) { _, c in
        VStack(spacing: 10) {
            c.2.frame(width: 240, height: 240)
            Text(c.0).font(.system(size: 16, weight: .bold))
            Text(c.1).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(width: 220)
            HStack(spacing: 14) {
                c.2.frame(width: 64, height: 64)
                c.2.frame(width: 32, height: 32)
                c.2.frame(width: 16, height: 16)
            }
            .padding(8)
            .background(Color(white: 0.85), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
.padding(28)
.background(Color(white: 0.96))
.environment(\.colorScheme, .light)

MainActor.assumeIsolated {
    let r = ImageRenderer(content: sheet)
    r.scale = 2
    let url = URL(fileURLWithPath: "docs/design/icon-concepts.jpg")
    if let img = r.nsImage, let tiff = img.tiffRepresentation,
       let png = NSBitmapImageRep(data: tiff)?.representation(using: .jpeg, properties: [.compressionFactor: 0.88]) {
        try! png.write(to: url)
        print("ok")
    }
}
