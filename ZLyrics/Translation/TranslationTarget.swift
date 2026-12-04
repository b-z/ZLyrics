// ZLyrics · MPL-2.0

import Foundation
import LyricsService

/// The language lyrics are translated into (Settings › Translation › 翻译成).
enum TranslationTarget {
    /// Native names: each reader looks for their own language.
    static let options: [(code: String, name: String)] = [
        ("zh-Hans", "简体中文"), ("zh-Hant", "繁體中文"), ("en", "English"), ("ja", "日本語"), ("ko", "한국어"),
        ("es", "Español"), ("fr", "Français"), ("de", "Deutsch"), ("pt", "Português"), ("it", "Italiano"),
        ("ru", "Русский"), ("uk", "Українська"), ("pl", "Polski"), ("nl", "Nederlands"), ("sv", "Svenska"),
        ("tr", "Türkçe"), ("ar", "العربية"), ("he", "עברית"), ("hi", "हिन्दी"), ("th", "ไทย"),
        ("vi", "Tiếng Việt"), ("id", "Bahasa Indonesia"), ("ms", "Bahasa Melayu"), ("fil", "Filipino"),
    ]

    static var code: String {
        if let c = UserDefaults.standard.string(forKey: PrefKey.translationTarget), options.contains(where: { $0.code == c }) { return c }
        return defaultCode
    }

    /// The interface language when it is Chinese or Japanese, else the first preferred language
    /// on the list, else English.
    static var defaultCode: String {
        let ui = Bundle.main.preferredLocalizations.first ?? "en"
        if ui == "zh-Hans" || ui == "zh-Hant" || ui == "ja" { return ui }
        for p in Locale.preferredLanguages {
            let l = Locale.Language(identifier: p)
            if l.languageCode?.identifier == "zh" { return l.script?.identifier == "Hant" ? "zh-Hant" : "zh-Hans" }
            if let base = l.languageCode?.identifier, options.contains(where: { $0.code == base }) { return base }
        }
        return "en"
    }

    static var locale: Locale { Locale(identifier: code) }
    static var name: String { name(code) }
    static func name(_ c: String) -> String { options.first { $0.code == c }?.name ?? c }
    /// For prompts: "Japanese (日本語)".
    static var englishName: String { englishName(code) }
    static func englishName(_ c: String) -> String {
        let en = Locale(identifier: "en").localizedString(forIdentifier: c) ?? c
        return "\(en) (\(name(c)))"
    }
    static var isChinese: Bool { code.hasPrefix("zh") }

    /// The target as named in the interface language, for the prompt people paste into a chatbot:
    /// "法语", "French", "フランス語".
    static var promptName: String { promptName(code) }
    static func promptName(_ c: String) -> String {
        switch c {
        case "zh-Hans": return String(localized: "简体中文")
        case "zh-Hant": return String(localized: "繁体中文（台湾用字）")
        default:
            let ui = Bundle.main.preferredLocalizations.first ?? "en"
            return Locale(identifier: ui).localizedString(forIdentifier: c) ?? englishName(c)
        }
    }

    /// Base language: "zh" for zh-Hans.
    static func base(_ code: String) -> String { String(code.split(separator: "-").first ?? Substring(code)) }

    /// The song is already in the target language: nothing to translate.
    static func matches(songLanguage: String?) -> Bool {
        guard let s = songLanguage else { return false }
        return base(s) == base(code)
    }

    /// Codes of the .lrcx translation tags that hold a translation into `target`. Untagged ones
    /// come from Chinese lyrics sites, so they count as Simplified Chinese.
    static func tagCodes(_ target: String = code) -> [String?] {
        switch target {
        case "zh-Hans": return ["zh-Hans", "zh", "zh-CN", nil]
        case "zh-Hant": return ["zh-Hant", "zh-TW", "zh-HK"]
        default: return [target]
        }
    }

    static func tags(_ target: String = code) -> [LyricsLine.Attachments.Tag] {
        tagCodes(target).map { LyricsLine.Attachments.Tag.translation(languageCode: $0) }
    }
}

extension TranslationVersion {
    /// Versions saved before targets existed are Simplified Chinese.
    var targetLanguage: String { language ?? "zh-Hans" }
    var isForTarget: Bool { targetLanguage == TranslationTarget.code }
}
