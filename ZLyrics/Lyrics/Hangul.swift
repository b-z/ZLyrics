// ZLyrics · MPL-2.0

import Foundation

/// Korean lyrics in Latin letters, the way they are sung rather than spelled: Revised
/// Romanization applied after the pronunciation rules (연음 liaison, 받침 neutralisation,
/// 비음화 nasalisation, 유음화 ㄹ-assimilation, ㅎ aspiration, 구개음화 palatalisation, and ㄴ
/// insertion in a few common compounds). 십육 → simnyuk, 같이 → gachi, 신라 → silla.
enum Hangul {
    static func romanize(_ text: String) -> String {
        var out = ""
        var word: [Syllable] = []
        func flush() {
            if !word.isEmpty { out += render(pronounce(word)); word = [] }
        }
        for ch in text {
            if let s = Syllable(ch) {
                word.append(s)
            } else {
                flush()
                out.append(ch)
            }
        }
        flush()
        return out
    }

    // MARK: Jamo

    private static let initials = ["ㄱ", "ㄲ", "ㄴ", "ㄷ", "ㄸ", "ㄹ", "ㅁ", "ㅂ", "ㅃ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅉ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
    private static let vowels = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo",
                                 "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
    private static let finals = ["", "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ", "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ",
                                 "ㅁ", "ㅂ", "ㅄ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]

    struct Syllable {
        var initial: String
        var vowel: Int        // index into `vowels`
        var final: String
        let text: Character

        init?(_ ch: Character) {
            guard let v = ch.unicodeScalars.first?.value, ch.unicodeScalars.count == 1, (0xAC00...0xD7A3).contains(v) else { return nil }
            let i = Int(v - 0xAC00)
            initial = Hangul.initials[i / 588]
            vowel = (i % 588) / 28
            final = Hangul.finals[i % 28]
            text = ch
        }
    }

    // MARK: Pronunciation

    /// Second parts of compounds that take an inserted ㄴ (십+육 → 십뉵 → 심뉵).
    private static let nInsertion: Set<String> = ["십육", "백육", "천육", "만육", "열여", "한여", "늦여", "첫여", "색연", "솜이", "맨입", "물엿", "콩엿", "막일", "꽃잎", "앞일", "뒷일", "옛일"]

    private static func pronounce(_ word: [Syllable]) -> [Syllable] {
        var s = word
        for k in 0..<max(0, s.count - 1) {
            var f = s[k].final
            var n = s[k + 1].initial
            let nextVowel = s[k + 1].vowel

            // ㄴ insertion in known compounds, before anything moves.
            if n == "ㅇ", !f.isEmpty, nInsertion.contains(String([s[k].text, s[k + 1].text])) {
                n = "ㄴ"
            }

            if n == "ㅇ" && !f.isEmpty && f != "ㅇ" {
                // Liaison: the final (or its second half) is sounded at the start of the next syllable.
                let moved: (stay: String, move: String)
                switch f {
                case "ㅎ": moved = ("", "ㅇ")
                case "ㄶ": moved = ("", "ㄴ")
                case "ㅀ": moved = ("", "ㄹ")
                case "ㄳ": moved = ("ㄱ", "ㅅ")
                case "ㄵ": moved = ("ㄴ", "ㅈ")
                case "ㄺ": moved = ("ㄹ", "ㄱ")
                case "ㄻ": moved = ("ㄹ", "ㅁ")
                case "ㄼ": moved = ("ㄹ", "ㅂ")
                case "ㄽ": moved = ("ㄹ", "ㅅ")
                case "ㄾ": moved = ("ㄹ", "ㅌ")
                case "ㄿ": moved = ("ㄹ", "ㅍ")
                case "ㅄ": moved = ("ㅂ", "ㅅ")
                default: moved = ("", f)
                }
                f = moved.stay
                n = moved.move
                // Palatalisation: 굳이 → 구지, 같이 → 가치.
                if nextVowel == 20 { if n == "ㄷ" { n = "ㅈ" } else if n == "ㅌ" { n = "ㅊ" } }
            } else if ["ㅎ", "ㄶ", "ㅀ"].contains(f) {
                // ㅎ before a consonant: aspirates it (좋다 → 조타) or disappears.
                let rest = f == "ㅎ" ? "" : (f == "ㄶ" ? "ㄴ" : "ㄹ")
                switch n {
                case "ㄱ": n = "ㅋ"; f = rest
                case "ㄷ": n = "ㅌ"; f = rest
                case "ㅈ": n = "ㅊ"; f = rest
                case "ㅅ": n = "ㅆ"; f = rest
                case "ㄴ": f = rest.isEmpty ? "ㄴ" : rest     // 놓는 → 논는
                default: f = rest
                }
            } else if n == "ㅎ" {
                // A stop before ㅎ merges into an aspirate: 축하 → 추카, 밝히다 → 발키다.
                switch neutral(f) {
                case "ㄱ": n = "ㅋ"; f = f == "ㄺ" ? "ㄹ" : ""
                case "ㄷ": n = (nextVowel == 20 ? "ㅊ" : "ㅌ"); f = ""
                case "ㅂ": n = "ㅍ"; f = f == "ㄼ" ? "ㄹ" : ""
                default: break
                }
            }

            // ㄺ before ㄱ keeps the ㄹ (맑게 → 말께).
            f = (f == "ㄺ" && n == "ㄱ") ? "ㄹ" : neutral(f)

            // ㄹ after a consonant other than ㄴ/ㄹ is read ㄴ (심리 → 심니, 백로 → 백노 → 뱅노).
            if n == "ㄹ" && !f.isEmpty && f != "ㄴ" && f != "ㄹ" { n = "ㄴ" }
            // Nasalisation before ㄴ/ㅁ.
            if n == "ㄴ" || n == "ㅁ" {
                switch f {
                case "ㄱ": f = "ㅇ"
                case "ㄷ": f = "ㄴ"
                case "ㅂ": f = "ㅁ"
                default: break
                }
            }
            // ㄹ-assimilation: 신라 → 실라, 설날 → 설랄.
            if f == "ㄴ" && n == "ㄹ" { f = "ㄹ" }
            if f == "ㄹ" && n == "ㄴ" { n = "ㄹ" }

            s[k].final = f
            s[k + 1].initial = n
        }
        if var last = s.last {
            last.final = neutral(last.final)
            s[s.count - 1] = last
        }
        return s
    }

    /// The seven sounds a final can have.
    private static func neutral(_ f: String) -> String {
        switch f {
        case "ㄲ", "ㅋ", "ㄳ", "ㄺ": return "ㄱ"
        case "ㅅ", "ㅆ", "ㅈ", "ㅊ", "ㅌ", "ㅎ": return "ㄷ"
        case "ㅍ", "ㄿ", "ㅄ": return "ㅂ"
        case "ㄵ", "ㄶ": return "ㄴ"
        case "ㄻ": return "ㅁ"
        case "ㄼ", "ㄽ", "ㄾ", "ㅀ": return "ㄹ"
        default: return f
        }
    }

    // MARK: Letters

    private static let initialLetters: [String: String] = [
        "ㄱ": "g", "ㄲ": "kk", "ㄴ": "n", "ㄷ": "d", "ㄸ": "tt", "ㄹ": "r", "ㅁ": "m", "ㅂ": "b", "ㅃ": "pp", "ㅅ": "s",
        "ㅆ": "ss", "ㅇ": "", "ㅈ": "j", "ㅉ": "jj", "ㅊ": "ch", "ㅋ": "k", "ㅌ": "t", "ㅍ": "p", "ㅎ": "h",
    ]
    private static let finalLetters: [String: String] = [
        "": "", "ㄱ": "k", "ㄴ": "n", "ㄷ": "t", "ㄹ": "l", "ㅁ": "m", "ㅂ": "p", "ㅇ": "ng",
    ]

    private static func render(_ word: [Syllable]) -> String {
        var r = ""
        for (k, s) in word.enumerated() {
            var initial = initialLetters[s.initial] ?? ""
            // ㄹㄹ is written ll.
            if s.initial == "ㄹ" && k > 0 && word[k - 1].final == "ㄹ" { initial = "l" }
            r += initial + vowels[s.vowel] + (finalLetters[s.final] ?? "")
        }
        return r
    }
}
