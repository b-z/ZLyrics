// ZLyrics · MPL-2.0

import SwiftUI
import AppKit

/// How the desktop lyrics stay readable over whatever is behind them.
enum DesktopTextStyle: String, CaseIterable, Identifiable {
    case outline, glow, thin, glass, subtitle, accentEdge
    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline: return "粗描边"
        case .glow: return "柔光投影"
        case .thin: return "细描边 + 柔光"
        case .glass: return "毛玻璃底"
        case .subtitle: return "字幕条"
        case .accentEdge: return "主题色描边"
        }
    }

    var note: String {
        switch self {
        case .outline: return "最清楚，边缘偏黑"
        case .glow: return "没有描边，白色背景上偏弱"
        case .thin: return "粗描边和柔光的折中"
        case .glass: return "文字后面一块模糊底板，在哪都清楚"
        case .subtitle: return "半透明黑条，像视频字幕"
        case .accentEdge: return "深色细边加主题色光晕"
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

/// A lively colour from an album cover for the highlight, or nil for a grey or near-black cover.
enum ArtworkColor {
    static func accent(from image: NSImage) -> Color? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let n = 32
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &pixels, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        // Weight every pixel by how colourful and bright it is; vote by hue.
        var bins = [(weight: Double, h: Double, s: Double, b: Double)](repeating: (0, 0, 0, 0), count: 18)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let c = NSColor(red: CGFloat(pixels[i]) / 255, green: CGFloat(pixels[i + 1]) / 255, blue: CGFloat(pixels[i + 2]) / 255, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
            c.getHue(&h, saturation: &s, brightness: &b, alpha: nil)
            guard s > 0.2, b > 0.25 else { continue }
            let w = Double(s * s * b)
            let k = min(17, Int(h * 18))
            bins[k].weight += w
            bins[k].h += Double(h) * w
            bins[k].s += Double(s) * w
            bins[k].b += Double(b) * w
        }
        guard let best = bins.max(by: { $0.weight < $1.weight }), best.weight > 4 else { return nil }
        let h = best.h / best.weight
        // Readable on dark glass and on the lyrics page: bright, moderately saturated.
        let s = min(max(best.s / best.weight, 0.35), 0.7)
        let b = max(best.b / best.weight, 0.9)
        return Color(hue: h, saturation: s, brightness: b)
    }
}
