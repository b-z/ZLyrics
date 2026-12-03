// ZLyrics · MPL-2.0

import AppKit

/// Before spending money: estimates what a song costs on the paid model and asks the user.
@MainActor
enum PaidConfirmation {
    enum Choice { case paid, local, skip }

    /// Rough yen per dollar, only for showing the estimate.
    private static let yenPerDollar = 155.0

    /// Asks whether to translate this song with the paid model. `reason` says why the free ones failed.
    static func ask(title: String, lines: [String], reason: String, localAvailable: Bool) async -> Choice {
        let model = Prefs.paidModel
        let estimate = await estimateDollars(model: model, title: title, lines: lines)
        let alert = NSAlert()
        alert.messageText = String(localized: "免费翻译都用不了，改用付费模型吗？")
        var info = String(localized: "「\(title)」\n\(reason)\n\n付费模型：\(model)\n")
        if let estimate {
            info += String(format: String(localized: "预计费用：不超过约 $%.4f（约 %.2f 日元），从 OpenRouter 余额扣。"), estimate, estimate * yenPerDollar)
        } else {
            info += String(localized: "费用：查不到这个模型的价格。")
        }
        alert.informativeText = info
        alert.addButton(withTitle: String(localized: "付费翻译"))
        if localAvailable { alert.addButton(withTitle: String(localized: "用本机翻译")) }
        alert.addButton(withTitle: String(localized: "这次不翻译"))
        NSApp.activate()
        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn: return .paid
        case .alertSecondButtonReturn: return localAvailable ? .local : .skip
        default: return .skip
        }
    }

    // MARK: Estimate

    private static var pricing: [String: (prompt: Double, completion: Double)] = [:]

    /// Price per token from OpenRouter's public model list (cached for the session).
    private static func price(of model: String) async -> (prompt: Double, completion: Double)? {
        if let hit = pricing[model] { return hit }
        guard let url = URL(string: "https://openrouter.ai/api/v1/models"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = json["data"] as? [[String: Any]] else { return nil }
        for m in list {
            guard let id = m["id"] as? String, let p = m["pricing"] as? [String: Any],
                  let prompt = Double(p["prompt"] as? String ?? ""), let completion = Double(p["completion"] as? String ?? "") else { continue }
            pricing[id] = (prompt, completion)
        }
        return pricing[model]
    }

    /// Tokens ≈ one per CJK character, one per ~3.5 other characters. Output ≈ a short Chinese
    /// line per input line. Errs high (about 1.5–2× in practice), so it reads as an upper bound.
    static func estimateDollars(model: String, title: String, lines: [String]) async -> Double? {
        guard let p = await price(of: model) else { return nil }
        func tokens(_ s: String) -> Double {
            var t = 0.0
            for u in s.unicodeScalars { t += (0x2E80...0x9FFF).contains(u.value) || (0xAC00...0xD7AF).contains(u.value) ? 1.0 : 1.0 / 3.5 }
            return t
        }
        let input = tokens(Prefs.aiPrompt) + tokens(title) + lines.reduce(0) { $0 + tokens($1) + 2 } + 20
        let output = lines.reduce(0.0) { acc, line in
            let cjk = line.unicodeScalars.contains { (0x2E80...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
            return acc + min(30, cjk ? Double(line.count) * 0.9 : Double(line.count) * 0.4) + 3
        }
        return input * p.prompt + output * p.completion
    }
}
