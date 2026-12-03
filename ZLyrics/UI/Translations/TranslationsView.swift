// ZLyrics · MPL-2.0

import SwiftUI

/// Every translation kept for the playing song: retranslate with a chosen engine, switch back to
/// an older version, fix single lines by hand, delete what is not wanted.
struct TranslationsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = true
    @State private var selection: UUID?
    @State private var showManual = false

    private var accent: Color { model.accent(accentHex, auto: autoAccent) }
    private var versions: [TranslationVersion] { model.translations.versions.reversed() }
    private var selected: TranslationVersion? {
        model.translations.versions.first { $0.id == selection } ?? model.translations.currentVersion ?? model.translations.versions.last
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            versionsColumn.frame(width: 260)
            linesColumn
        }
        .padding(24)
        .frame(minWidth: 860, minHeight: 560)
        .onChange(of: model.translations.current) { _, id in if id != nil { selection = id } }
        .onChange(of: model.track?.id) { _, _ in selection = nil; showManual = false }
        .sheet(isPresented: $showManual) { ManualTranslationSheet().environmentObject(model) }
    }

    // MARK: Versions

    private var versionsColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("管理译文").font(.system(size: 18, weight: .bold))
                if let t = model.track {
                    Text("\(model.displayTitle) · \(t.artist)").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            retranslateBar
            Button {
                showManual = true
            } label: {
                Label("用 ChatGPT 等自己翻译…", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity)
            }
            .disabled(model.lyrics == nil || model.language == "zh")
            .help("复制一段 prompt 给 ChatGPT、Claude、Gemini 等，把回答贴回来就能用；不需要 API key")
            status
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(versions) { versionRow($0) }
                    if versions.isEmpty {
                        Text(emptyText).font(.system(size: 12)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 30)
                    }
                }
            }
            Spacer(minLength: 0)
            Button(model.translations.current == nil ? String(localized: "现在不显示译文") : String(localized: "不显示译文")) { model.useTranslation(nil) }
                .disabled(model.translations.current == nil)
                .help("保留所有版本，只是不显示")
        }
    }

    private var emptyText: String {
        if model.lyrics == nil { return String(localized: "现在没有歌词。") }
        if model.language == "zh" { return String(localized: "中文歌不需要翻译。") }
        return String(localized: "还没有译文。点上面的「重新翻译」。")
    }

    private var retranslateBar: some View {
        HStack(spacing: 8) {
            Button {
                model.translate(force: true)
            } label: {
                Label("重新翻译", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .help("先用免费渠道；都不行时问你是否用付费模型")
            Menu {
                Section("只用这一种") {
                    ForEach(AIProvider.allCases) { p in
                        Button("\(p.title) 免费模型") { model.translate(force: true, route: .free(p)) }
                            .disabled(p.apiKey == nil || Prefs.models(p).isEmpty)
                    }
                    Button("付费模型（先估价再确认）") { model.translate(force: true, route: .paid) }
                        .disabled(AIProvider.openrouter.apiKey == nil)
                    Button("本机翻译") { model.translate(force: true, route: .local) }
                }
                Divider()
                Button("翻译设置…") { WindowManager.shared.showSettings() }
            } label: {
                Image(systemName: "chevron.down")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("指定用哪种方式翻译")
            .accessibilityLabel("选择翻译方式")
        }
        .disabled(model.lyrics == nil || model.language == "zh" || isRunning)
    }

    private var isRunning: Bool {
        if case .running = model.translationState { return true }
        return false
    }

    @ViewBuilder
    private var status: some View {
        switch model.translationState {
        case .running(let name):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("\(name)翻译中…").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("取消") { model.cancelTranslation() }.controlSize(.small)
            }
        case .failed(let message):
            Text(message).font(.system(size: 11)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        case .idle:
            EmptyView()
        }
    }

    private func versionRow(_ v: TranslationVersion) -> some View {
        let inUse = model.translations.current == v.id
        let isSelected = selected?.id == v.id
        return Button {
            selection = v.id
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: inUse ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(inUse ? accent : .secondary.opacity(0.5))
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(v.source).font(.system(size: 13, weight: .medium)).lineLimit(2)
                    Text(detail(v)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? accent.opacity(0.16) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("使用这个版本") { model.useTranslation(v.id) }.disabled(inUse)
            Button("复制一份") { selection = model.duplicateTranslation(v.id) }
            Divider()
            Button("删除", role: .destructive) { model.deleteTranslation(v.id) }
        }
    }

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMMd HH:mm")
        return f
    }()

    private func detail(_ v: TranslationVersion) -> String {
        var parts = [Self.dateFormat.string(from: v.date), "\(v.pairs.count) 行"]
        if v.edited { parts.append(String(localized: "改过")) }
        if model.translations.current == v.id { parts.append(String(localized: "使用中")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Lines

    @ViewBuilder
    private var linesColumn: some View {
        if let v = selected {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(v.source).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        Text("点译文直接改，回车保存；同样的句子一起改。译文错行时，右键某句可整体上移或下移。").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("删除") { model.deleteTranslation(v.id) }
                    Button("复制一份") { selection = model.duplicateTranslation(v.id) }
                    Button(model.translations.current == v.id ? String(localized: "使用中") : String(localized: "使用这个版本")) { model.useTranslation(v.id) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.translations.current == v.id)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(model.translationRows(v.id).enumerated()), id: \.element.line) { k, row in
                            TranslationRow(original: row.original, translation: row.translation) { text in
                                model.editTranslation(v.id, line: row.line, text: text)
                            }
                            .contextMenu {
                                Button("从这句起，译文下移一行") { model.shiftTranslation(v.id, from: k, by: 1) }
                                Button("从这句起，译文上移一行") { model.shiftTranslation(v.id, from: k, by: -1) }
                            }
                            Divider().opacity(0.5)
                        }
                    }
                }
                .id("\(v.id)-\(model.revision)")
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "character.bubble").font(.system(size: 34)).foregroundStyle(.secondary)
                Text("翻译后，每次的结果都会留在这里，可以随时换回去。").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// One line: the original, and its translation as an editable field.
private struct TranslationRow: View {
    let original: String
    let translation: String
    let save: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(original)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            TextField("（没有译文）", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(text == translation ? .primary : Color.accentColor)
                .frame(maxWidth: .infinity, alignment: .leading)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { _, now in if !now { commit() } }
        }
        .padding(.vertical, 7)
        .onAppear { text = translation }
    }

    private func commit() {
        if text != translation { save(text) }
    }
}

/// Translate with any chatbot: copy the prompt, paste the answer back, done.
private struct ManualTranslationSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var answer = ""
    @State private var copied = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("用 ChatGPT 等自己翻译").font(.system(size: 17, weight: .bold))
            step(1, String(localized: "复制 prompt，贴给 ChatGPT、Claude、Gemini 等任意一个")) {
                HStack(spacing: 8) {
                    Button {
                        guard let prompt = model.manualTranslationPrompt() else { return }
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(prompt, forType: .string)
                        copied = true
                    } label: {
                        Label(copied ? String(localized: "已复制") : String(localized: "复制 prompt"), systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .controlSize(.large)
                    Link("打开 ChatGPT", destination: URL(string: "https://chatgpt.com/")!)
                        .font(.system(size: 12))
                        .pointerStyle(.link)
                    Spacer()
                }
            }
            step(2, String(localized: "把它的回答整段贴到下面")) {
                TextEditor(text: $answer)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(alignment: .topLeading) {
                        if answer.isEmpty {
                            Text("1. 第一句的译文\n2. 第二句的译文\n…").font(.system(size: 13)).foregroundStyle(.tertiary)
                                .padding(.horizontal, 11).padding(.vertical, 6).allowsHitTesting(false)
                        }
                    }
                    .frame(minHeight: 220)
            }
            if let error {
                Text(error).font(.system(size: 12)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("会存成一个新版本，之后可以逐句修改或换回旧版本。").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("使用这份译文") { importAnswer() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 560)
    }

    private func step<Content: View>(_ n: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(n)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 18, height: 18).background(Color.accentColor, in: Circle())
                Text(title).font(.system(size: 13, weight: .medium))
            }
            content()
        }
    }

    private func importAnswer() {
        switch model.importManualTranslation(answer) {
        case .success: dismiss()
        case .failure(let e): error = e.message
        }
    }
}
