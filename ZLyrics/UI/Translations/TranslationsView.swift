// ZLyrics · MPL-2.0

import SwiftUI

/// Every translation kept for the playing song: retranslate with a chosen engine, switch back to
/// an older version, fix single lines by hand, delete what is not wanted.
struct TranslationsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    @AppStorage(PrefKey.accentAuto) private var autoAccent = false
    @State private var selection: UUID?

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
        .onChange(of: model.track?.id) { _, _ in selection = nil }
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
            Button(model.translations.current == nil ? "现在不显示译文" : "不显示译文") { model.useTranslation(nil) }
                .disabled(model.translations.current == nil)
                .help("保留所有版本，只是不显示")
        }
    }

    private var emptyText: String {
        if model.lyrics == nil { return "现在没有歌词。" }
        if model.language == "zh" { return "中文歌不需要翻译。" }
        return "还没有译文。点上面的「重新翻译」。"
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
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    private func detail(_ v: TranslationVersion) -> String {
        var parts = [Self.dateFormat.string(from: v.date), "\(v.pairs.count) 行"]
        if v.edited { parts.append("改过") }
        if model.translations.current == v.id { parts.append("使用中") }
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
                        Text("点译文直接改，回车保存；同样的句子一起改。").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("删除") { model.deleteTranslation(v.id) }
                    Button("复制一份") { selection = model.duplicateTranslation(v.id) }
                    Button(model.translations.current == v.id ? "使用中" : "使用这个版本") { model.useTranslation(v.id) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.translations.current == v.id)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(model.translationRows(v.id), id: \.line) { row in
                            TranslationRow(original: row.original, translation: row.translation) { text in
                                model.editTranslation(v.id, line: row.line, text: text)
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
