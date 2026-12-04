// ZLyrics · MPL-2.0

import Foundation
import NaturalLanguage
import Translation

struct TranslationFailure: Error {
    let message: String
}

/// Translations keyed by 0-based position in the input, and who made them (e.g. the model that
/// answered, which may be any of a fallback list).
struct TranslatedLines {
    var lines: [Int: String]
    var by: String
}

/// Something that turns numbered sung lines into Simplified Chinese.
protocol LyricsTranslator {
    var name: String { get }
    func translate(title: String, artist: String, lines: [String], sourceLanguage: String?) async throws -> TranslatedLines
}

// MARK: - AI (open models over an OpenAI-compatible API)

/// Hosted open-weight models. Both speak the OpenAI chat-completions protocol.
enum AIProvider: String, CaseIterable, Identifiable {
    case groq, openrouter
    var id: String { rawValue }

    var title: String {
        switch self {
        case .groq: return "Groq"
        case .openrouter: return "OpenRouter"
        }
    }
    var endpoint: URL {
        switch self {
        case .groq: return URL(string: "https://api.groq.com/openai/v1/chat/completions")!
        case .openrouter: return URL(string: "https://openrouter.ai/api/v1/chat/completions")!
        }
    }
    /// Free models, tried in order (comma-separated in Settings). Groq's free tier costs nothing.
    var defaultModel: String {
        switch self {
        case .groq: return "qwen/qwen3.8-27b"
        case .openrouter: return "nvidia/nemotron-3-ultra-550b-a55b:free, baidu/ernie-5.5-flash-preview:free, google/gemma-4-31b-it:free"
        }
    }
    /// The paid model used (after asking) when every free one fails.
    static let defaultPaidModel = "google/gemma-4-31b-it"
    /// Where to create an API key.
    var keyPage: URL {
        switch self {
        case .groq: return URL(string: "https://console.groq.com/keys")!
        case .openrouter: return URL(string: "https://openrouter.ai/settings/keys")!
        }
    }
    var apiKey: String? { KeyStore.read(account: rawValue) }
}

/// Translates through Groq or OpenRouter with the user's own API key.
struct AITranslator: LyricsTranslator {
    let provider: AIProvider
    /// Tried in order; OpenRouter falls back by itself, Groq uses the first.
    let models: [String]
    var paid = false
    var name: String { paid ? String(localized: "付费模型 \(models.first ?? "")") : String(localized: "\(provider.title) 免费模型") }

    /// The user's free models for a provider.
    static func free(_ provider: AIProvider) -> AITranslator {
        AITranslator(provider: provider, models: Prefs.models(provider))
    }

    /// The paid OpenRouter model.
    static var paidModel: AITranslator {
        AITranslator(provider: .openrouter, models: [Prefs.paidModel], paid: true)
    }

    /// The default system prompt for a target: in Chinese for Chinese, in English otherwise.
    static func systemPrompt(for target: String = TranslationTarget.code) -> String {
        switch target {
        case "zh-Hans": return chinesePrompt
        case "zh-Hant": return chinesePrompt.replacingOccurrences(of: "请译成简体中文", with: "请译成繁体中文（台湾用字）")
        default: return englishPrompt.replacingOccurrences(of: "{LANGUAGE}", with: TranslationTarget.englishName(target))
        }
    }

    static let chinesePrompt = """
    你是资深歌词译者。用户会给出一首歌的歌名、歌手，以及「行号<TAB>原文」格式的歌词，请译成简体中文。

    先通读整首歌，弄清它在讲什么、谁在对谁说话、情绪是什么，再逐行翻译：
    - 按意思翻，不按字面翻。俚语、习语、固定搭配、双关、文化典故，要译出它在这里的真实含义，用中文里自然的说法表达；字面直译读起来奇怪的，一定是理解错了。
      例：let the cat out of the bag → 说漏了嘴；break a leg → 祝你好运；over the moon → 高兴极了；it's raining cats and dogs → 下着倾盆大雨。
    - 前后文连贯：同一个人称、称呼、意象前后一致；一句话被拆成两行时，两行合起来读要通顺。
    - 简短自然，有中文歌词的感觉，不添加原文没有的意思，不加括号注释。
    - 逐行对应：一行原文对应一行译文。即使两行连起来才是一句话，也要分成两行各自翻译，绝不合并、不拆分、不调换顺序。重复的行用同一个译文。
    - 纯拟声词（la la、oh、na na 等）、本身已是中文的行：不输出这一行。
    只输出「行号<TAB>原文<TAB>译文」，每行一条：行号和原文照抄输入，不要任何其他文字。
    """

    static let englishPrompt = """
    You are an experienced lyrics translator. The user gives a song's title and artist, and its lyrics as "line number<TAB>original". Translate them into {LANGUAGE}.

    Read the whole song first: what it is about, who is speaking to whom, and the mood. Then translate line by line:
    - Translate the meaning, not the words. Slang, idioms, set phrases, puns and cultural references must come out as what they really mean here, said the way a native speaker would; a literal rendering that reads oddly means it was misunderstood.
    - Keep it consistent: the same person, form of address and image stay the same throughout; when one sentence is split over two lines, the two lines must read well together.
    - Short and natural, like lyrics written in {LANGUAGE}. Add nothing that is not in the original, and no notes in brackets.
    - One line in, one line out. Even when two lines form one sentence, translate them as two lines; never merge, split or reorder lines. Repeated lines get the same translation.
    - Skip lines that are only vocal sounds (la la, oh, na na…) and lines already in {LANGUAGE}.
    Output only "line number<TAB>original<TAB>translation", one per line, with the number and original copied from the input, and nothing else.
    """

    func translate(title: String, artist: String, lines: [String], sourceLanguage: String?) async throws -> TranslatedLines {
        var prompt = TranslationTarget.isChinese
            ? "歌名：\(title)\n歌手：\(artist)\n\n"
            : "Title: \(title)\nArtist: \(artist)\nTranslate into: \(TranslationTarget.englishName)\n\n"
        for (i, line) in lines.enumerated() { prompt += "\(i + 1)\t\(line)\n" }
        let (output, model) = try await completeWithModel(system: Prefs.aiPrompt, user: prompt)
        let parsed = Self.align(output, to: lines)
        if parsed.isEmpty {
            let reply = output.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)
            throw TranslationFailure(message: reply.isEmpty ? String(localized: "没有返回译文。") : String(localized: "没有按格式返回译文：\(reply)"))
        }
        // Too few lines line up: the model merged or skipped lines. Better the next model than
        // translations shifted onto the wrong lines.
        if Double(parsed.count) < Double(lines.count) * 0.6 {
            throw TranslationFailure(message: String(localized: "译文和原文对不上（\(parsed.count)/\(lines.count) 行），换下一个模型。"))
        }
        return TranslatedLines(lines: parsed, by: "\(provider.title) · \(model)")
    }

    /// One chat completion; returns the assistant's text.
    func complete(system: String, user: String) async throws -> String {
        try await completeWithModel(system: system, user: user).text
    }

    /// One chat completion; returns the assistant's text and the model that wrote it.
    func completeWithModel(system: String, user: String) async throws -> (text: String, model: String) {
        let r = try await completeDetailed(system: system, user: user)
        return (r.text, r.model)
    }

    /// A web page the answer drew on (OpenRouter's web search).
    struct Source: Codable, Equatable {
        var title: String
        var url: URL
    }

    /// `webSearch`: OpenRouter only, lets the model search the web first (paid per search from the
    /// account's credit, about a cent at most); the pages it used come back as `sources`.
    func completeDetailed(system: String, user: String, webSearch: Bool = false, maxTokens: Int = 8000) async throws -> (text: String, model: String, sources: [Source]) {
        guard let key = provider.apiKey, !key.isEmpty else {
            throw TranslationFailure(message: String(localized: "还没有填 \(provider.title) 的 API key。到「设置 › 翻译」里填。"))
        }
        var body: [String: Any] = [
            "model": models.first ?? provider.defaultModel,
            "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
            "temperature": 0.3,
            "max_tokens": maxTokens,
        ]
        if webSearch && provider == .openrouter {
            body["tools"] = [["type": "openrouter:web_search",
                              "parameters": ["engine": "parallel", "mode": "fast", "max_results": 5, "max_uses": 2]]]
        }
        // Translation needs no chain of thought: it only costs time and tokens.
        switch provider {
        case .groq:
            if models.first?.contains("qwen") == true { body["reasoning_effort"] = "none" }
        case .openrouter:
            body["reasoning"] = ["enabled": false]
            if models.count > 1 { body["models"] = models }
        }
        var request = URLRequest(url: provider.endpoint, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if provider == .openrouter {
            request.setValue("ZLyrics", forHTTPHeaderField: "X-Title")
            request.setValue("https://github.com/b-z/ZLyrics", forHTTPHeaderField: "HTTP-Referer")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw TranslationFailure(message: String(localized: "连不上 \(provider.title)：\(error.localizedDescription)"))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let apiMessage = ((json?["error"] as? [String: Any])?["message"] as? String)
            ?? String(data: data.prefix(300), encoding: .utf8) ?? ""
        switch status {
        case 200: break
        case 401, 403: throw TranslationFailure(message: String(localized: "\(provider.title) 的 API key 无效或没有权限。"))
        case 404: throw TranslationFailure(message: String(localized: "\(provider.title) 上找不到模型 \((models.joined(separator: ", ")))，可能已下线。到「设置 › 翻译」换一个。"))
        case 429:
            // OpenRouter puts the upstream reason (e.g. a free model's shared pool) in metadata.raw.
            let raw = ((json?["error"] as? [String: Any])?["metadata"] as? [String: Any])?["raw"] as? String
            let shared = raw?.contains("upstream") == true || raw?.contains("rate-limited upstream") == true
            throw TranslationFailure(message: shared
                ? String(localized: "免费模型暂时都被限流（共享额度占满，不是你的账号问题）。")
                : String(localized: "\(provider.title) 的额度用完或请求太频繁，稍后再试。\(raw.map { String(localized: "（\($0.prefix(120))）") } ?? "")"))
        case 402: throw TranslationFailure(message: paid
            ? String(localized: "\(provider.title) 余额或这个 key 的消费上限不够了。")
            : String(localized: "\(provider.title) 余额是负数，连免费模型也用不了；充值后恢复。"))
        default: throw TranslationFailure(message: String(localized: "\(provider.title) 返回 \(status)：\(apiMessage.prefix(200))"))
        }
        guard let choice = (json?["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any] else {
            throw TranslationFailure(message: String(localized: "\(provider.title) 的回复看不懂：\(apiMessage.prefix(200))"))
        }
        let text = message["content"] as? String ?? ""
        if text.isEmpty, let reason = choice["finish_reason"] as? String {
            throw TranslationFailure(message: String(localized: "\(provider.title) 没有给出译文（\(reason)）。"))
        }
        // Some models still wrap a hidden chain of thought in <think>…</think>.
        let clean = text.replacingOccurrences(of: #"(?s)<think>.*?</think>"#, with: "", options: .regularExpression)
        let sources: [Source] = ((message["annotations"] as? [[String: Any]]) ?? []).compactMap { a in
            guard let c = a["url_citation"] as? [String: Any], let s = c["url"] as? String, let url = URL(string: s) else { return nil }
            return Source(title: (c["title"] as? String) ?? url.host() ?? s, url: url)
        }
        return (clean, json?["model"] as? String ?? models.first ?? provider.defaultModel, sources)
    }

    /// Maps the reply onto the lines (0-based). Rows are "12<TAB>原文<TAB>译文": the echoed original
    /// decides which line a translation belongs to, so a merged or skipped line cannot shift the
    /// rest. Rows without an echo ("12<TAB>译文") are trusted by number only if nearly every line
    /// came back.
    static func align(_ output: String, to lines: [String]) -> [Int: String] {
        var echoed: [(n: Int, original: String, text: String)] = []
        var bare: [Int: String] = [:]
        let numbered = try! NSRegularExpression(pattern: #"^\s*(\d+)\s*(?:\t|[.:：、|｜)]\s*|\s+)(.*\S)\s*$"#)
        for row in output.components(separatedBy: .newlines) {
            let parts = row.components(separatedBy: "\t")
            if parts.count >= 3, let n = Int(parts[0].trimmingCharacters(in: .whitespaces)) {
                let text = parts[2...].joined(separator: " ").trimmingCharacters(in: .whitespaces)
                if !text.isEmpty { echoed.append((n, parts[1], text)) }
                continue
            }
            let ns = row as NSString
            if let m = numbered.firstMatch(in: row, range: NSRange(location: 0, length: ns.length)),
               let n = Int(ns.substring(with: m.range(at: 1))), (1...lines.count).contains(n) {
                bare[n - 1] = ns.substring(with: m.range(at: 2))
            }
        }
        if echoed.isEmpty {
            return Double(bare.count) >= Double(lines.count) * 0.9 ? bare : [:]
        }
        var result: [Int: String] = [:]
        for row in echoed {
            let guess = row.n - 1
            var best: (index: Int, score: Double)?
            for i in max(0, guess - 3)...min(lines.count - 1, max(0, guess + 3)) where result[i] == nil {
                let score = similarity(row.original, lines[i]) - (i == guess ? 0 : 0.05)
                if score > (best?.score ?? 0) { best = (i, score) }
            }
            if let best, best.score >= 0.75 { result[best.index] = row.text }
        }
        return result
    }

    /// Shared characters (ignoring spaces and punctuation): 1 = same, ~0.67 = one line is two merged.
    private static func similarity(_ a: String, _ b: String) -> Double {
        func chars(_ s: String) -> [Character: Int] {
            s.lowercased().filter { $0.isLetter || $0.isNumber }.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        }
        let x = chars(a), y = chars(b)
        let total = x.values.reduce(0, +) + y.values.reduce(0, +)
        guard total > 0 else { return 0 }
        let common = x.reduce(0) { $0 + min($1.value, y[$1.key] ?? 0) }
        return 2 * Double(common) / Double(total)
    }
}

// MARK: - Key store

/// API keys live in ~/Library/Application Support/ZLyrics/keys.json, readable only by the user.
/// (Not the Keychain: an ad-hoc signed app would be asked for Keychain access after every update.)
enum KeyStore {
    private static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ZLyrics/keys.json")
    }

    private static func all() -> [String: String] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    static func read(account: String) -> String? {
        all()[account].flatMap { $0.isEmpty ? nil : $0 }
    }

    static func write(_ value: String, account: String) {
        var keys = all()
        keys[account] = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value.trimmingCharacters(in: .whitespacesAndNewlines)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(keys) else { return }
        FileManager.default.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

// MARK: - Apple (on-device)

/// macOS Translation framework: offline, free, immediate, more literal.
/// Needs the language pack to be downloaded (Settings › Translation offers it).
struct AppleTranslator: LyricsTranslator {
    let name = String(localized: "本机翻译")

    func translate(title: String, artist: String, lines: [String], sourceLanguage: String?) async throws -> TranslatedLines {
        guard #available(macOS 26.0, *) else {
            throw TranslationFailure(message: String(localized: "本机翻译需要 macOS 26。"))
        }
        let code = sourceLanguage ?? NLLanguageRecognizer.dominantLanguage(for: lines.joined(separator: "\n"))?.rawValue
        guard let code else { throw TranslationFailure(message: String(localized: "认不出歌词的语言。")) }
        let source = Locale.Language(identifier: code)
        let target = Locale.Language(identifier: TranslationTarget.code)
        let status = await LanguageAvailability().status(from: source, to: target)
        switch status {
        case .installed: break
        case .supported: throw TranslationFailure(message: String(localized: "本机翻译还没有下载这门语言。到「设置 › 翻译」里下载后再试。"))
        default: throw TranslationFailure(message: String(localized: "本机翻译不支持这门语言（\(code)）。"))
        }
        let session = TranslationSession(installedSource: source, target: target)
        let requests = lines.enumerated().map { TranslationSession.Request(sourceText: $0.element, clientIdentifier: String($0.offset)) }
        let responses = try await session.translations(from: requests)
        var result: [Int: String] = [:]
        for r in responses {
            if let id = r.clientIdentifier, let i = Int(id) { result[i] = r.targetText }
        }
        return TranslatedLines(lines: result, by: name)
    }
}
