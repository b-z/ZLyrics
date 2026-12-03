// ZLyrics · MPL-2.0

import SwiftUI
import AppKit

/// How the desktop lyrics stay readable over whatever is behind them.
enum DesktopTextStyle: String, CaseIterable, Identifiable {
    case outline, glow, thin, glass, subtitle, accentEdge
    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline: return String(localized: "粗描边")
        case .glow: return String(localized: "柔光投影")
        case .thin: return String(localized: "细描边 + 柔光")
        case .glass: return String(localized: "毛玻璃底")
        case .subtitle: return String(localized: "字幕条")
        case .accentEdge: return String(localized: "主题色描边")
        }
    }

    var note: String {
        switch self {
        case .outline: return String(localized: "最清楚，边缘偏黑")
        case .glow: return String(localized: "没有描边，白色背景上偏弱")
        case .thin: return String(localized: "粗描边和柔光的折中")
        case .glass: return String(localized: "文字后面一块模糊底板，在哪都清楚")
        case .subtitle: return String(localized: "半透明黑条，像视频字幕")
        case .accentEdge: return String(localized: "深色细边加主题色光晕")
        }
    }

    /// Styles that put a plate behind the text (hidden while the hover plate shows).
    var hasPlate: Bool { self == .glass || self == .subtitle }
}

extension View {
    /// Applies a desktop text style to the whole lyrics block. `plate`: draw the style's backing
    /// plate (glass or subtitle bar). `glassBackdrop`: what the glass blurs — nil means the real
    /// windows behind (a behind-window visual effect); the design sheet passes a picture instead.
    @ViewBuilder
    func desktopTextStyle(_ style: DesktopTextStyle, accent: Color, plate: Bool = true, glassBackdrop: AnyView? = nil) -> some View {
        switch style {
        case .outline:
            compositingGroup()
                .shadow(color: .black, radius: 0.6)
                .shadow(color: .black.opacity(0.9), radius: 0.9)
                .shadow(color: .black.opacity(0.75), radius: 1.6)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        case .glow:
            compositingGroup()
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                .shadow(color: .black.opacity(0.55), radius: 12)
                .shadow(color: .black.opacity(0.3), radius: 24)
        case .thin:
            compositingGroup()
                .shadow(color: .black.opacity(0.55), radius: 0.5)
                .shadow(color: .black.opacity(0.35), radius: 1)
                .shadow(color: .black.opacity(0.4), radius: 9, y: 1)
        case .glass:
            let text = compositingGroup().shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .padding(.horizontal, 18).padding(.vertical, 10)
            text.background {
                if plate {
                    ZStack {
                        if let glassBackdrop {
                            glassBackdrop.blur(radius: 14)
                        } else {
                            BehindWindowBlur()
                        }
                        Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.32)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.2), lineWidth: 0.8))
                }
            }
        case .subtitle:
            padding(.horizontal, 16).padding(.vertical, 8)
                .background(.black.opacity(plate ? 0.58 : 0), in: RoundedRectangle(cornerRadius: 10))
        case .accentEdge:
            let edge = Color(red: 0.05, green: 0.2, blue: 0.24)
            compositingGroup()
                .shadow(color: edge, radius: 0.6)
                .shadow(color: edge.opacity(0.9), radius: 1.2)
                .shadow(color: accent.opacity(0.45), radius: 10)
        }
    }
}

/// Blurs the windows behind a transparent window (the floating lyrics panel).
struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// The highlight colour taken from an album cover: the hue that covers the most of the picture
/// (colourfulness only tips the balance; skin counts less), made bright enough to read. A small vivid patch on a
/// mostly dark cover no longer wins. Nil for grey or near-black covers.
enum ArtworkColor {
    static func accent(from image: NSImage) -> Color? {
        analyse(image).map { Color(hue: $0.h, saturation: $0.s, brightness: $0.b) }
    }

    static func analyse(_ image: NSImage) -> (h: Double, s: Double, b: Double)? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let n = 40
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &pixels, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))

        let binCount = 24
        var weight = [Double](repeating: 0, count: binCount)
        var count = [Double](repeating: 0, count: binCount)
        var sumX = [Double](repeating: 0, count: binCount), sumY = [Double](repeating: 0, count: binCount)
        var sumS = [Double](repeating: 0, count: binCount), sumB = [Double](repeating: 0, count: binCount)
        var visible = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let c = NSColor(red: CGFloat(pixels[i]) / 255, green: CGFloat(pixels[i + 1]) / 255, blue: CGFloat(pixels[i + 2]) / 255, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
            c.getHue(&h, saturation: &s, brightness: &b, alpha: nil)
            guard b > 0.12 else { continue }   // black says nothing about colour
            visible += 1
            guard s > 0.08 else { continue }   // grey: counted in the area, votes for no hue
            let k = min(binCount - 1, Int(Double(h) * Double(binCount)))
            // Faces are on most covers; skin would make every portrait orange. Let it count less,
            // so the scene or the backdrop decides.
            let skin = (0.02...0.11).contains(Double(h)) && (0.15...0.65).contains(Double(s)) ? 0.3 : 1
            let w = (0.3 + Double(s)) * skin   // mostly area; colourfulness tips the balance
            weight[k] += w
            count[k] += skin
            let angle = Double(h) * 2 * .pi
            sumX[k] += cos(angle) * w; sumY[k] += sin(angle) * w
            sumS[k] += Double(s) * w; sumB[k] += Double(b) * w
        }
        guard visible > 0 else { return nil }
        // A hue is a neighbourhood: let each bin borrow half its neighbours' votes.
        var best: (bin: Int, score: Double)?
        for k in 0..<binCount {
            let l = (k + binCount - 1) % binCount, r = (k + 1) % binCount
            let score = weight[k] + 0.5 * (weight[l] + weight[r])
            let share = (count[k] + count[l] + count[r]) / visible
            guard share >= 0.08 else { continue }
            if score > (best?.score ?? 0) { best = (k, score) }
        }
        guard let k = best?.bin else { return nil }
        let bins = [(k + binCount - 1) % binCount, k, (k + 1) % binCount]
        let w = bins.map { weight[$0] }.reduce(0, +)
        let x = bins.map { sumX[$0] }.reduce(0, +), y = bins.map { sumY[$0] }.reduce(0, +)
        var hue = atan2(y, x) / (2 * .pi)
        if hue < 0 { hue += 1 }
        let sat = bins.map { sumS[$0] }.reduce(0, +) / w
        // Readable on dark glass and on the lyrics page: bright, gently saturated.
        return (hue, min(max(sat * 1.25, 0.3), 0.62), 0.92)
    }
}
