// ZLyrics · MPL-2.0

import SwiftUI
import AppKit

/// The typeface family of the lyrics (Settings › Appearance › Font).
enum LyricFontFamily: String, CaseIterable, Identifiable {
    case sans, serif, rounded
    var id: String { rawValue }

    var title: String {
        switch self {
        case .sans: return String(localized: "无衬线")
        case .serif: return String(localized: "衬线")
        case .rounded: return String(localized: "圆体")
        }
    }

    static var current: LyricFontFamily {
        LyricFontFamily(rawValue: UserDefaults.standard.string(forKey: PrefKey.lyricFont) ?? "") ?? .sans
    }
}

/// A lyric font: size, weight, family and the language of the text (which picks the Chinese,
/// Japanese or Korean face). Drawing and the karaoke measurement both use `nsFont`, so the fill
/// lines up with the glyphs.
struct LyricFontSpec: Hashable {
    var size: CGFloat
    var weight: Font.Weight
    var family: LyricFontFamily
    /// BCP 47 of the text ("ja", "zh-Hant"…); nil: the system's languages.
    var language: String?

    var key: String { "\(family.rawValue)|\(language ?? "-")|\(size)|\(weight)" }

    /// SwiftUI font. The system family stays `.system`, exactly as before, so its Han forms still
    /// follow the view's locale.
    @MainActor var font: Font {
        family == .sans ? .system(size: size, weight: weight) : Font(nsFont)
    }

    @MainActor var nsFont: NSFont { LyricFontSpec.cache(self) }

    private static var made: [LyricFontSpec: NSFont] = [:]

    @MainActor private static func cache(_ spec: LyricFontSpec) -> NSFont {
        if let f = made[spec] { return f }
        let f = spec.make()
        made[spec] = f
        return f
    }

    private func make() -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: Self.nsWeight(weight))
        guard family != .sans else { return base }
        let design: NSFontDescriptor.SystemDesign = family == .serif ? .serif : .rounded
        var descriptor = base.fontDescriptor.withDesign(design) ?? base.fontDescriptor
        // The Latin designs have no Han, kana or hangul: name a matching East Asian face first.
        let fallbacks = eastAsianFaces().compactMap { name in
            NSFont(name: name, size: size).map { _ in NSFontDescriptor(name: name, size: size) }
        }
        if !fallbacks.isEmpty { descriptor = descriptor.addingAttributes([.cascadeList: fallbacks]) }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    private var bold: Bool { [.semibold, .bold, .heavy, .black].contains(weight) }

    /// PostScript names, most fitting first. Faces this Mac lacks are skipped.
    private func eastAsianFaces() -> [String] {
        let lang = Locale.Language(identifier: language ?? Locale.preferredLanguages.first ?? "en")
        let code = lang.languageCode?.identifier ?? "en"
        let traditional = lang.script?.identifier == "Hant" || ["TW", "HK", "MO"].contains(lang.region?.identifier ?? "")
        switch (family, code) {
        case (.serif, "ja"): return [bold ? "HiraMinProN-W6" : "HiraMinProN-W3"]
        case (.serif, "ko"): return [bold ? "NanumMyeongjoBold" : "NanumMyeongjo", "AppleMyungjo"]
        case (.serif, _):
            let sc = bold ? "STSongti-SC-Bold" : "STSongti-SC-Regular", tc = bold ? "STSongti-TC-Bold" : "STSongti-TC-Regular"
            return (traditional ? [tc, sc] : [sc, tc]) + [bold ? "HiraMinProN-W6" : "HiraMinProN-W3"]
        case (.rounded, "ja"): return ["HiraMaruProN-W4"]
        case (.rounded, "ko"): return []
        case (.rounded, _):
            let sc = bold ? "STYuanti-SC-Bold" : "STYuanti-SC-Regular", tc = bold ? "STYuanti-TC-Bold" : "STYuanti-TC-Regular"
            return (traditional ? [tc, sc] : [sc, tc]) + ["HiraMaruProN-W4"]
        default: return []
        }
    }

    static func nsWeight(_ w: Font.Weight) -> NSFont.Weight {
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

extension View {
    /// Lyrics text in the chosen family, its East Asian face picked from the view's locale.
    func lyricFont(size: CGFloat, weight: Font.Weight = .medium) -> some View {
        modifier(LyricFontModifier(size: size, weight: weight))
    }
}

private struct LyricFontModifier: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.locale) private var locale
    @AppStorage(PrefKey.lyricFont) private var familyRaw = LyricFontFamily.sans.rawValue

    func body(content: Content) -> some View {
        let spec = LyricFontSpec(size: size, weight: weight, family: LyricFontFamily(rawValue: familyRaw) ?? .sans,
                                 language: locale.identifier.isEmpty ? nil : locale.identifier)
        content.font(spec.font)
    }
}
