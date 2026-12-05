// ZLyrics · MPL-2.0

import SwiftUI

/// Where the lyrics show.
enum DisplayMode: String, CaseIterable, Identifiable {
    case desktop, menuBar, hidden
    var id: String { rawValue }
    var title: String {
        switch self {
        case .desktop: return String(localized: "桌面")
        case .menuBar: return String(localized: "菜单栏")
        case .hidden: return String(localized: "隐藏")
        }
    }
}

/// The four desktop styles from the prototype.
/// How the line being sung is coloured.
enum HighlightMode: String, CaseIterable, Identifiable {
    /// The sung part fills in smoothly, even partway through a character.
    case karaoke
    /// The whole current line in the accent colour.
    case line
    var id: String { rawValue }
    var title: String {
        switch self {
        case .karaoke: return String(localized: "卡拉 OK（随演唱渐变填色）")
        case .line: return String(localized: "整句高亮")
        }
    }
}

enum LyricsStyle: String, CaseIterable, Identifiable {
    case simple, bilingual, learn, scroll
    var id: String { rawValue }
    var title: String {
        switch self {
        case .simple: return String(localized: "简洁 · 一行")
        case .bilingual: return String(localized: "双语")
        case .learn: return String(localized: "学唱 · 逐字 + 注音")
        case .scroll: return String(localized: "滚动 · 三行")
        }
    }
    var detail: String {
        switch self {
        case .simple: return String(localized: "只有当前一句。")
        case .bilingual: return String(localized: "原文 + 译文。和译文同一种语言的歌只显示一行。")
        case .learn: return String(localized: "逐字高亮、假名注音、罗马音、译文。")
        case .scroll: return String(localized: "上一句、当前句、下一句。")
        }
    }
}

/// UserDefaults keys; views read them with @AppStorage, the model with `Prefs`.
enum PrefKey {
    static let displayMode = "displayMode"
    static let style = "style"
    static let showTranslation = "showTranslation"
    static let showFurigana = "showFurigana"
    static let showJyutping = "showJyutping"
    /// HighlightMode raw value.
    static let highlight = "highlight"
    /// [track id: Bool] and [artist: Bool]: songs and singers marked (or unmarked) as Cantonese.
    static let cantoneseSongs = "cantoneseSongs"
    static let cantoneseArtists = "cantoneseArtists"
    static let showRomaji = "showRomaji"            // Japanese
    static let showKoreanRomaji = "showKoreanRomaji"
    static let locked = "locked"
    static let fontSize = "fontSize"
    static let lyricFont = "lyricFont"
    static let lyricsOnTop = "lyricsOnTop"
    static let textStyle = "textStyle"
    static let accentAuto = "accentAuto"
    static let accent = "accent"
    static let autoTranslate = "autoTranslate"
    static let useAI = "useAI"
    static let paidModel = "paidModel"
    /// Offer the paid model (with a confirmation and price) when every free one fails.
    static let allowPaid = "allowPaid"
    static let aiPrompt = "aiPrompt"
    static let autoCheckUpdates = "autoCheckUpdates"
    static let lastUpdateCheck = "lastUpdateCheck"
    static let skippedVersion = "skippedVersion"
    /// One custom prompt per target language (it names the language). Simplified Chinese keeps the
    /// key from before targets existed.
    static func aiPrompt(for target: String) -> String { target == "zh-Hans" ? aiPrompt : "\(aiPrompt).\(target)" }
    static let translationTarget = "translationTarget"
    /// Language of "About this song": "" follows the translation target, "ui" the interface, else a code.
    static let aboutLanguage = "aboutLanguage"
    /// The lyrics page shows "About this song" on the right.
    static let lyricsAboutOpen = "lyricsAboutOpen"
    static let showPinyin = "showPinyin"
    static func aiModel(_ p: AIProvider) -> String { "aiModel." + p.rawValue }
    static let useAppleTranslation = "useAppleTranslation"
    static let hideWhenPaused = "hideWhenPaused"
    static let hideInFullScreen = "hideInFullScreen"
    static let onboarded = "onboarded"
    static let showDockIcon = "showDockIcon"
    static let disabledServices = "disabledServices"
}

enum Prefs {
    static let defaults = UserDefaults.standard

    static func register() {
        defaults.register(defaults: [
            PrefKey.displayMode: DisplayMode.desktop.rawValue,
            PrefKey.style: LyricsStyle.bilingual.rawValue,
            PrefKey.showTranslation: true,
            PrefKey.autoCheckUpdates: true,
            PrefKey.showFurigana: true,
            PrefKey.showJyutping: true,
            PrefKey.highlight: HighlightMode.karaoke.rawValue,
            PrefKey.showRomaji: false,
            PrefKey.showKoreanRomaji: false,
            PrefKey.locked: false,
            PrefKey.fontSize: 34.0,
            PrefKey.accent: "#F2B66D",
            PrefKey.accentAuto: true,
            PrefKey.textStyle: DesktopTextStyle.accentEdge.rawValue,
            PrefKey.autoTranslate: true,
            PrefKey.useAI: true,
            PrefKey.allowPaid: true,
            PrefKey.useAppleTranslation: true,
            PrefKey.hideWhenPaused: false,
            PrefKey.hideInFullScreen: true,
            PrefKey.onboarded: false,
            PrefKey.showDockIcon: true,
            PrefKey.disabledServices: "163,Gecimi,Syair",
        ])
    }

    static var displayMode: DisplayMode { DisplayMode(rawValue: defaults.string(forKey: PrefKey.displayMode) ?? "") ?? .desktop }
    static var showDockIcon: Bool { defaults.bool(forKey: PrefKey.showDockIcon) }
    static var locked: Bool { defaults.bool(forKey: PrefKey.locked) }
    static var autoTranslate: Bool { defaults.bool(forKey: PrefKey.autoTranslate) }
    static var useAI: Bool { defaults.bool(forKey: PrefKey.useAI) }
    static var allowPaid: Bool { defaults.bool(forKey: PrefKey.allowPaid) }
    static var paidModel: String {
        let m = (defaults.string(forKey: PrefKey.paidModel) ?? "").trimmingCharacters(in: .whitespaces)
        return m.isEmpty ? AIProvider.defaultPaidModel : m
    }
    static func models(_ p: AIProvider) -> [String] {
        aiModel(p).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    /// The model the user typed for a provider; empty = the provider's default.
    static func aiModel(_ p: AIProvider) -> String {
        let m = (defaults.string(forKey: PrefKey.aiModel(p)) ?? "").trimmingCharacters(in: .whitespaces)
        return m.isEmpty ? p.defaultModel : m
    }
    /// The user's own system prompt for the current target; empty = built-in.
    static var aiPrompt: String {
        let s = (defaults.string(forKey: PrefKey.aiPrompt(for: TranslationTarget.code)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? AITranslator.systemPrompt() : s
    }
    static var useAppleTranslation: Bool { defaults.bool(forKey: PrefKey.useAppleTranslation) }
    static var hideWhenPaused: Bool { defaults.bool(forKey: PrefKey.hideWhenPaused) }
    static var hideInFullScreen: Bool { defaults.bool(forKey: PrefKey.hideInFullScreen) }
    static var disabledServices: Set<String> {
        Set((defaults.string(forKey: PrefKey.disabledServices) ?? "").split(separator: ",").map(String.init))
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0xF2B66D
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// Accent choices offered in settings (from the prototype).
let accentOptions: [(name: String, hex: String)] = [
    (String(localized: "琥珀"), "#F2B66D"), (String(localized: "青绿"), "#8FD3C8"), (String(localized: "淡紫"), "#B9A6FF"), (String(localized: "白"), "#FFFFFF"),
]
