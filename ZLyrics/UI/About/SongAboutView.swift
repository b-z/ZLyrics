// ZLyrics · MPL-2.0

import SwiftUI
import AppKit

/// "About this song": a few sentences by the AI, made only when asked.
struct SongAboutView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var about = SongAboutModel.shared
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.track == nil ? String(localized: "没有在播放") : model.displayTitle)
                    .font(.system(size: 18, weight: .bold)).lineLimit(2)
                if let t = model.track {
                    Text([t.artist, t.album].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Divider()
            content
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(width: 480, height: 480, alignment: .topLeading)
        .onAppear { about.refresh() }
        .onChange(of: model.track?.id) { _, _ in about.refresh(); copied = false }
    }

    @ViewBuilder private var content: some View {
        switch about.state {
        case .empty:
            VStack(alignment: .leading, spacing: 10) {
                Text("让 AI 用几句话介绍这首歌：歌手、发行时间、词曲作者、背景，以及歌词在讲什么。")
                    .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                Text(webNote).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("生成简介") { about.generate() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.track == nil)
                    copyPromptButton
                }
                .padding(.top, 4)
            }
        case .loading(let engine):
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("正在请 \(engine) 写简介…").font(.system(size: 13)).foregroundStyle(.secondary)
            }
        case .done(let info):
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(info.text).font(.system(size: 14)).lineSpacing(4).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !info.sources.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("参考").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            ForEach(info.sources, id: \.url) { s in
                                Link(destination: s.url) {
                                    Text(s.title).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .font(.system(size: 12))
                                .help(s.url.absoluteString)
                            }
                        }
                    }
                }
            }
            Text(info.web ? String(localized: "\(info.model) 联网查资料后写的；AI 也可能弄错。")
                          : String(localized: "\(info.model) 没有联网，只凭记忆写的，事实部分可能有错。"))
                .font(.system(size: 11)).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("重新生成") { about.generate() }
                Button(copied ? String(localized: "已复制") : String(localized: "复制")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(info.text, forType: .string)
                    copied = true
                }
            }
        case .failed(let message):
            Text(message).font(.system(size: 12)).foregroundStyle(.secondary).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("再试一次") { about.generate() }
                copyPromptButton
            }
        }
    }

    private var webNote: String {
        SongAboutModel.engines.contains(where: \.1)
            ? String(localized: "会先用 OpenRouter 联网查资料：模型免费，搜索每次不到 0.01 美元，从 OpenRouter 余额扣。查不了时改用免费模型凭记忆写。")
            : String(localized: "没有 OpenRouter key，不能联网：免费模型只凭记忆写，冷门歌可能说错。")
    }

    private var copyPromptButton: some View {
        Button("复制提示词，自己问 ChatGPT") {
            guard let prompt = about.manualPrompt() else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(prompt, forType: .string)
        }
        .buttonStyle(.link)
        .font(.system(size: 12))
        .disabled(model.track == nil)
    }
}
