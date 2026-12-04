// ZLyrics · MPL-2.0

import SwiftUI
import Translation
import UniformTypeIdentifiers
import LyricsService

/// The settings window: a sidebar of pages.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case appearance = "外观", language = "语言", sources = "歌词来源", translation = "翻译", backup = "导入导出", about = "关于", sponsor = "赞助作者"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .appearance: return String(localized: "外观")
            case .language: return String(localized: "语言")
            case .sources: return String(localized: "歌词来源")
            case .translation: return String(localized: "翻译")
            case .backup: return String(localized: "导入导出")
            case .about: return String(localized: "关于")
            case .sponsor: return String(localized: "赞助作者")
            }
        }
        var symbol: String {
            switch self {
            case .appearance: return "paintpalette"
            case .language: return "globe"
            case .sources: return "magnifyingglass"
            case .translation: return "character.bubble"
            case .backup: return "arrow.up.arrow.down.square"
            case .about: return "info.circle"
            case .sponsor: return "heart"
            }
        }
    }

    @ObservedObject private var router = SettingsRouter.shared
    private var page: Binding<Page> { $router.page }

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: page) { p in
                Label(p.title, systemImage: p.symbol).tag(p)
            }
            .navigationSplitViewColumnWidth(170)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form {
                switch router.page {
                case .appearance: AppearanceSettings()
                case .language: LanguageSettings()
                case .sources: SourceSettings()
                case .translation: TranslationSettings()
                case .backup: BackupSettings()
                case .about: AboutSettings()
                case .sponsor: SponsorSettings()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(router.page.title)
        }
        .frame(width: 760, height: 680)
    }
}

/// Which settings page is showing, so other places (the menu bar's 赞助作者) can open one.
final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()
    // ZL_DIAG_PAGE=翻译 opens another page first (diagnostic snapshots).
    @Published var page: SettingsView.Page = SettingsView.Page(rawValue: ProcessInfo.processInfo.environment["ZL_DIAG_PAGE"] ?? "") ?? .appearance
}

private struct AppearanceSettings: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.style) private var styleRaw = LyricsStyle.bilingual.rawValue
    @AppStorage(PrefKey.fontSize) private var fontSize = 34.0
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.showDockIcon) private var showDockIcon = true
    @AppStorage(PrefKey.showJyutping) private var showJyutping = true
    @AppStorage(PrefKey.highlight) private var highlightRaw = HighlightMode.karaoke.rawValue
    @AppStorage(PrefKey.textStyle) private var textStyleRaw = DesktopTextStyle.accentEdge.rawValue
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @AppStorage(PrefKey.lyricFont) private var fontFamily = LyricFontFamily.sans.rawValue

    var body: some View {
        Section {
            Toggle("在 Dock 显示图标", isOn: $showDockIcon)
                .onChange(of: showDockIcon) { _, _ in WindowManager.applyDockIcon() }
        } footer: {
            Text("菜单栏图标总是在。点 Dock 图标打开歌词页。").font(.caption).foregroundStyle(.secondary)
        }
        Section {
            Picker("当前一句", selection: $highlightRaw) {
                ForEach(HighlightMode.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.radioGroup)
        } header: {
            Text("高亮")
        }
        Section {
            Picker("文字样式", selection: $textStyleRaw) {
                ForEach(DesktopTextStyle.allCases) { style in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(style.title)
                            Text(style.note).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 190, alignment: .leading)
                        TextStylePreview(style: style, accent: model.accent(accentHex, auto: autoAccent))
                    }
                    .padding(.vertical, 3)
                    .tag(style.rawValue)
                }
            }
            .pickerStyle(.radioGroup)
        } header: {
            Text("桌面歌词")
        } footer: {
            Text("让歌词在白色窗口、照片等背景上都看得清。").font(.caption).foregroundStyle(.secondary)
        }
        HidingSettings()
        Section {
            Toggle("粤语歌显示粤拼", isOn: $showJyutping)
        } footer: {
            Text("写成书面语的粤语歌认不出来：在歌词上点「粤拼」标记一次，同一歌手的歌以后自动显示。粤拼数据来自 rime-cantonese（CC BY 4.0）。")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section("显示风格") {
            Picker("风格", selection: $styleRaw) {
                ForEach(LyricsStyle.allCases) { s in
                    VStack(alignment: .leading) {
                        Text(s.title)
                        Text(s.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(s.rawValue)
                }
            }
            .pickerStyle(.radioGroup)
        }
        Section("文字") {
            Picker("字体", selection: $fontFamily) {
                ForEach(LyricFontFamily.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            LabeledContent("大小") {
                HStack {
                    Slider(value: $fontSize, in: 20...64, step: 1)
                    Text("\(Int(fontSize))").monospacedDigit().frame(width: 28)
                }
            }
            LabeledContent("强调色") {
                HStack(spacing: 10) {
                    ForEach(accentOptions, id: \.hex) { option in
                        Button {
                            accentHex = option.hex
                        } label: {
                            Circle().fill(Color(hex: option.hex))
                                .frame(width: 22, height: 22)
                                .overlay(Circle().stroke(Color.primary, lineWidth: accentHex == option.hex ? 2 : 0).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .help(option.name)
                        .accessibilityLabel(option.name)
                    }
                }
                .disabled(autoAccent)
                .opacity(autoAccent ? 0.4 : 1)
            }
            Toggle(isOn: $autoAccent) {
                HStack(spacing: 8) {
                    Text("跟随专辑封面")
                    if autoAccent, let c = model.artworkAccent {
                        Circle().fill(c).frame(width: 14, height: 14).help("现在这首歌取到的颜色")
                    }
                }
            }
            .help("从当前歌曲的封面取一个鲜明的颜色；封面是黑白的就用上面选的颜色")
            Button("把桌面歌词放回屏幕下方中间") { WindowManager.shared.resetPanelPosition() }
        }
    }
}

private struct SourceSettings: View {
    @AppStorage(PrefKey.disabledServices) private var disabled = "163,Gecimi,Syair"

    var body: some View {
        Section {
            ForEach(LyricsProviders.Service.allCases, id: \.rawValue) { s in
                Toggle(name(s), isOn: Binding(
                    get: { !set.contains(s.rawValue) },
                    set: { on in
                        var x = set
                        if on { x.remove(s.rawValue) } else { x.insert(s.rawValue) }
                        disabled = x.sorted().joined(separator: ",")
                    }))
            }
        } footer: {
            Text("每首歌会同时搜索打开的来源，自动挑匹配度最高的一份。歌词保存在 ~/Music/ZLyrics；LyricsX 存在 ~/Music/LyricsX 里的歌词也会直接读取。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var set: Set<String> { Set(disabled.split(separator: ",").map(String.init)) }

    private func name(_ s: LyricsProviders.Service) -> String {
        switch s {
        case .lrclib: return String(localized: "LRCLIB（开放歌词库，适合外语歌）")
        case .netease: return String(localized: "网易云音乐（目前接口要求验证，基本搜不到）")
        case .qq: return String(localized: "QQ 音乐")
        case .kugou: return String(localized: "酷狗（常有逐字）")
        case .gecimi: return String(localized: "歌词迷")
        case .syair: return "Syair"
        }
    }
}

private struct TranslationSettings: View {
    @AppStorage(PrefKey.autoTranslate) private var autoTranslate = true
    @AppStorage(PrefKey.useAI) private var useAI = true
    @AppStorage(PrefKey.useAppleTranslation) private var useApple = true
    @AppStorage(PrefKey.allowPaid) private var allowPaid = true
    @AppStorage(PrefKey.paidModel) private var paidModel = ""
    /// The custom prompt of the target shown in the picker (each target keeps its own).
    @State private var aiPrompt = UserDefaults.standard.string(forKey: PrefKey.aiPrompt(for: TranslationTarget.code)) ?? ""
    @AppStorage(PrefKey.translationTarget) private var target = TranslationTarget.code
    @EnvironmentObject private var model: AppModel
    @State private var downloadLanguage = "en"
    @State private var downloadConfig: TranslationSession.Configuration?

    var body: some View {
        Section {
            Toggle("外语歌自动显示译文", isOn: $autoTranslate)
            LabeledContent("翻译成") {
                Button(TranslationTarget.name(target)) { SettingsRouter.shared.page = .language }
                    .buttonStyle(.link)
                    .help("在「语言」页修改")
            }
        }
        Section {
            LabeledContent("① 歌词来源自带的") {
                Text("人工翻译，最准，总是优先").foregroundStyle(.secondary)
            }
            Toggle(isOn: $useAI) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("② AI 翻译（开源模型）")
                    Text("像歌词的译文，几秒钟。先用 Groq、OpenRouter 的免费模型，付费前先问你。").font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle(isOn: $useApple) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("③ 本机翻译（macOS）")
                    Text("离线、免费、立刻出结果，偏直译。上面都没有时兜底。").font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("先用哪里的译文")
        }
        ForEach(AIProvider.allCases) { p in
            Section {
                AIProviderFields(provider: p)
            } header: {
                Text("免费渠道 · \(p.title)")
            }
        }
        Section {
            Toggle("免费的都不行时，问我要不要用付费模型", isOn: $allowPaid)
            TextField("付费模型（OpenRouter）", text: $paidModel, prompt: Text(AIProvider.defaultPaidModel))
                .disabled(!allowPaid)
        } header: {
            Text("付费渠道")
        } footer: {
            Text("每次付费前都会弹窗，写明预计费用；不点「付费翻译」就不花钱。用 OpenRouter 的 key 和余额。")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section {
            TextEditor(text: Binding(get: { aiPrompt.isEmpty ? AITranslator.systemPrompt(for: target) : aiPrompt },
                                     set: { aiPrompt = $0 == AITranslator.systemPrompt(for: target) ? "" : $0 }))
                .font(.system(size: 12))
                .frame(height: 120)
            Button("恢复默认") { aiPrompt = "" }.disabled(aiPrompt.isEmpty)
                .onChange(of: aiPrompt) { _, v in
                    let key = PrefKey.aiPrompt(for: target)
                    if v.isEmpty { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(v, forKey: key) }
                }
        } header: {
            Text("AI 翻译提示词")
        } footer: {
            Text("歌词以「行号<TAB>原文」发送；回复须是「行号<TAB>原文<TAB>译文」，靠原文对齐，防止串行。").font(.caption).foregroundStyle(.secondary)
        }
        Section {
            HStack {
                Picker("下载本机翻译语言包", selection: $downloadLanguage) {
                    Text("英语").tag("en"); Text("日语").tag("ja"); Text("法语").tag("fr")
                    Text("西班牙语").tag("es"); Text("韩语").tag("ko"); Text("德语").tag("de"); Text("中文").tag("zh-Hans")
                }
                Button("下载") {
                    downloadConfig = .init(source: Locale.Language(identifier: downloadLanguage), target: Locale.Language(identifier: target))
                }
            }
        } footer: {
            Text("译文和歌词存在一起，下次播放直接显示，不再翻译。").font(.caption).foregroundStyle(.secondary)
        }
        .translationTask(downloadConfig) { session in
            try? await session.prepareTranslation()
        }
    }
}

/// Model and API key for one provider, plus a one-line test.
private struct AIProviderFields: View {
    let provider: AIProvider
    @State private var model = ""
    @State private var key = ""
    @State private var test: String?
    @State private var testing = false

    var body: some View {
        TextField("模型", text: $model, prompt: Text(provider.defaultModel), axis: .vertical)
            .onSubmit(saveModel)
        SecureField("API key", text: $key)
            .onSubmit(saveKey)
        HStack {
            Link("去 \(provider.title) 创建 key", destination: provider.keyPage)
            Spacer()
            Button(testing ? String(localized: "测试中…") : String(localized: "保存并测试")) {
                saveModel(); saveKey(); runTest()
            }
            .disabled(testing || key.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        if let test {
            Text(test).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        }
        Text(note).font(.caption).foregroundStyle(.secondary)
            .onAppear {
                model = UserDefaults.standard.string(forKey: PrefKey.aiModel(provider)) ?? ""
                key = provider.apiKey ?? ""
            }
    }

    private var note: String {
        switch provider {
        case .groq: return String(localized: "默认 Qwen 3.8 27B（预览版）。免费档每天约 1000 次，一首歌一次。不填 key 就跳过。")
        case .openrouter: return String(localized: "默认依次试三个免费模型（Nemotron 3 Ultra → ERNIE 5.5 → Gemma 4），一个限流就换下一个。累计充值不到 10 美元每天 50 次，满 10 美元每天 1000 次。多个模型用逗号隔开。")
        }
    }

    private func saveModel() {
        UserDefaults.standard.set(model.trimmingCharacters(in: .whitespaces), forKey: PrefKey.aiModel(provider))
    }

    private func saveKey() { KeyStore.write(key, account: provider.rawValue) }

    private func runTest() {
        testing = true
        test = nil
        Task {
            let start = Date()
            do {
                let r = try await AITranslator.free(provider)
                    .translate(title: String(localized: "测试"), artist: "", lines: ["The stars are dancing on the river tonight"], sourceLanguage: "en")
                test = String(localized: "✓ \(String(format: "%.1f", Date().timeIntervalSince(start))) 秒（\(r.by)）：\(r.lines[0] ?? "")")
            } catch {
                test = "✗ " + ((error as? TranslationFailure)?.message ?? error.localizedDescription)
            }
            testing = false
        }
    }
}

private struct HidingSettings: View {
    @AppStorage(PrefKey.hideInFullScreen) private var hideInFullScreen = true
    @AppStorage(PrefKey.hideWhenPaused) private var hideWhenPaused = false
    @AppStorage(PrefKey.locked) private var locked = false

    var body: some View {
        Section {
            Toggle("其他 app 全屏时隐藏（看视频、放幻灯片）", isOn: $hideInFullScreen)
            Toggle("暂停时隐藏", isOn: $hideWhenPaused)
            Toggle("锁定：鼠标穿透歌词", isOn: $locked)
        } header: {
            Text("何时隐藏")
        } footer: {
            Text("锁定后，鼠标移到歌词上不再出现控件；在菜单栏面板里解锁。").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A sung line in `style` over white paper on the left and a dark photo-like strip on the right,
/// so the preview shows how it reads on both.
private struct TextStylePreview: View {
    let style: DesktopTextStyle
    let accent: Color
    private static let line = LyricsLine(content: String(localized: "夢が大きすぎて"), position: 0)

    var body: some View {
        ZStack {
            backdrop
            // Half sung, so both the highlight and the plain white show.
            LyricLineText(line: Self.line, sung: 3.5, size: 20, accent: accent, mode: .karaoke)
                .desktopTextStyle(style, accent: accent, glassBackdrop: AnyView(backdrop))
                .scaleEffect(style.hasPlate ? 0.78 : 1)
        }
        .frame(width: 250, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12)))
    }

    private var backdrop: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.white
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(0..<6, id: \.self) { k in
                        RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.2)).frame(width: [90, 110, 100, 115, 80, 105][k], height: 4)
                    }
                }
                .padding(6)
            }
            LinearGradient(colors: [Color(red: 0.55, green: 0.75, blue: 0.95), Color(red: 0.25, green: 0.35, blue: 0.5), Color(red: 0.55, green: 0.3, blue: 0.2)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .frame(width: 250, height: 58)
    }
}


/// Version, where the code lives, and the projects it builds on.
private struct AboutSettings: View {
    private static let repo = URL(string: "https://github.com/b-z/ZLyrics")!
    @ObservedObject private var updater = Updater.shared
    @AppStorage(PrefKey.autoCheckUpdates) private var autoCheck = true

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return String(localized: "版本 \(v)（\(b)）")
    }

    var body: some View {
        Section {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("ZLyrics").font(.system(size: 18, weight: .bold))
                    Text(version).font(.system(size: 12)).foregroundStyle(.secondary)
                    Text("免费、开源（MPL-2.0）的桌面歌词").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 4)
            LabeledContent("更新") {
                HStack(spacing: 10) {
                    updateStatus.font(.system(size: 12)).foregroundStyle(.secondary)
                    Button("检查更新") { Task { await updater.check(userInitiated: true) } }
                        .disabled(updater.state == .checking || updater.state == .installing)
                }
            }
            Toggle("每天自动检查一次", isOn: $autoCheck)
            LabeledContent("源代码") { Link("github.com/b-z/ZLyrics", destination: Self.repo).pointerStyle(.link) }
            LabeledContent("反馈问题") {
                Link("提交 issue", destination: Self.repo.appendingPathComponent("issues")).pointerStyle(.link)
            }
            LabeledContent("参与开发") {
                Link("提交 PR 贡献代码", destination: Self.repo.appendingPathComponent("pulls")).pointerStyle(.link)
            }
        }

        Section("致谢") {
            VStack(alignment: .leading, spacing: 6) {
                credit("LyricsKit", "https://github.com/b-z/LyricsKit", String(localized: "歌词搜索"))
                credit("LyricsX", "https://github.com/ddddxxx/LyricsX", String(localized: "部分代码改编自它（ddddxxx，MPL-2.0）"))
                credit("mediaremote-adapter", "https://github.com/ungive/mediaremote-adapter", String(localized: "读取「正在播放」（ungive，BSD-3）"))
                credit("rime-cantonese", "https://github.com/rime/rime-cantonese", String(localized: "粤拼数据（CanCLID，CC BY 4.0）"))
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder private var updateStatus: some View {
        switch updater.state {
        case .idle: EmptyView()
        case .checking: Text("正在检查…")
        case .upToDate: Text("已是最新版本")
        case .available(let r):
            Button("安装 \(r.version)") { Task { await updater.install(r) } }.buttonStyle(.link)
        case .installing: Text("正在下载安装…")
        case .failed(let message): Text(message)
        }
    }

    private func credit(_ name: String, _ url: String, _ what: String) -> some View {
        HStack(spacing: 6) {
            Link(destination: URL(string: url)!) {
                Text(name).underline().foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)
            Text(what).foregroundStyle(.secondary)
        }
        .font(.system(size: 12))
    }
}

/// GitHub Sponsors and WeChat, as two equal cards.
private struct SponsorSettings: View {
    private static let sponsors = URL(string: "https://github.com/sponsors/b-z")!
    private static let pink = Color(red: 0.86, green: 0.38, blue: 0.64)

    var body: some View {
        Section {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Image(systemName: "heart.fill").font(.system(size: 30)).foregroundStyle(Self.pink)
                    Text("请作者喝杯咖啡").font(.system(size: 17, weight: .semibold))
                    Text("ZLyrics 是我业余时间做的。如果它让你听歌更开心，欢迎赞助。")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                HStack(alignment: .top, spacing: 16) {
                    card {
                        Image(systemName: "creditcard").font(.system(size: 34, weight: .light)).foregroundStyle(Self.pink)
                            .frame(width: 140, height: 140)
                            .background(Self.pink.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        Text("GitHub Sponsors").font(.system(size: 13, weight: .semibold))
                        Text("每月或一次性，支持信用卡").font(.system(size: 11)).foregroundStyle(.secondary)
                        Link(destination: Self.sponsors) {
                            Text("去赞助").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 120, height: 28)
                                .background(Self.pink, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .pointerStyle(.link)
                    }
                    card {
                        if let url = Bundle.main.url(forResource: "wechat-reward", withExtension: "jpg"), let qr = NSImage(contentsOf: url) {
                            Image(nsImage: qr).resizable().interpolation(.high).frame(width: 140, height: 140)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        Text("微信赞赏").font(.system(size: 13, weight: .semibold))
                        Text("用微信扫一扫").font(.system(size: 11)).foregroundStyle(.secondary)
                        Color.clear.frame(height: 28)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 8) { content() }
            .frame(width: 220)
            .padding(.vertical, 18)
            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.08), lineWidth: 0.5))
    }
}

/// Export everything to one file; import another Mac's file without losing anything here.
private struct BackupSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var message: String?
    @State private var failed = false

    var body: some View {
        Section {
            Text("换一台 Mac 时，把歌词和所有译文版本带过去，不用重新翻译（省下 AI 的额度和费用）。")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LabeledContent("导出") {
                Button("导出备份…") { export() }
            }
            LabeledContent("导入") {
                Button("导入备份…") { importBackup() }
            }
            if let message {
                Text(message).font(.system(size: 12)).foregroundStyle(failed ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        Section("导入是合并，不是覆盖") {
            VStack(alignment: .leading, spacing: 6) {
                Text("• 本机没有的歌词加进来；本机已有的歌词保持不变。")
                Text("• 译文版本两边都保留，同一个版本只留一份；正在使用的仍是本机选的那个。")
                Text("• 「不显示歌词」「粤语歌」等标记合并进来。")
                Text("• 不包含 API key。")
            }
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private func export() {
        let panel = NSSavePanel()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = String(localized: "ZLyrics 备份 \(f.string(from: Date())).zip")
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let n = try Backup.export(to: url)
            failed = false
            message = String(localized: "已导出 \(n.lyrics) 首歌词、\(n.translations) 首歌的译文到「\(url.lastPathComponent)」。")
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let report = try Backup.importArchive(url)
            failed = false
            message = String(localized: "导入完成：") + report.summary
            model.reload()
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }
}

/// Settings › Language: the interface, what lyrics are translated into, and what "About this
/// song" is written in.
private struct LanguageSettings: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(PrefKey.translationTarget) private var target = TranslationTarget.code
    @AppStorage(PrefKey.aboutLanguage) private var aboutLanguage = ""

    var body: some View {
        InterfaceLanguageSection()
        Section {
            Picker("翻译成", selection: $target) {
                ForEach(TranslationTarget.options, id: \.code) { Text(verbatim: $0.name).tag($0.code) }
            }
            .onChange(of: target) { _, _ in model.targetChanged() }
        } footer: {
            Text("外语歌的译文用这个语言。和它相同语言的歌不翻译。").font(.caption).foregroundStyle(.secondary)
        }
        Section {
            Picker("「关于这首歌」", selection: $aboutLanguage) {
                Text("和翻译语言相同").tag("")
                Text("和界面语言相同").tag("ui")
                Divider()
                ForEach(TranslationTarget.options, id: \.code) { Text(verbatim: $0.name).tag($0.code) }
            }
        } footer: {
            Text("AI 写歌曲简介用的语言。").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The app's own interface language, apart from the system's (written to AppleLanguages).
private struct InterfaceLanguageSection: View {
    static let options: [(code: String, name: String)] = [("", ""), ("zh-Hans", "简体中文"), ("en", "English"), ("ja", "日本語")]
    @State private var choice: String = (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String])?.first ?? ""
    @State private var changed = false

    var body: some View {
        Section {
            Picker("界面语言", selection: $choice) {
                ForEach(Self.options, id: \.code) { o in
                    if o.code.isEmpty { Text("跟随系统").tag(o.code) } else { Text(verbatim: o.name).tag(o.code) }
                }
            }
            .onChange(of: choice) { _, code in
                if code.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
                else { UserDefaults.standard.set([code], forKey: "AppleLanguages") }
                changed = true
            }
            if changed {
                HStack {
                    Text("重新打开 ZLyrics 后生效。").foregroundStyle(.secondary)
                    Spacer()
                    Button("现在重新打开") { Self.relaunch() }
                }
            }
        }
    }

    static func relaunch() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
}
