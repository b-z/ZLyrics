// ZLyrics · MPL-2.0

import SwiftUI
import AppKit

/// "About this song": the collapsible right sidebar of the lyrics page. A few sentences by the AI,
/// made only when asked.
struct SongAboutPanel: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var about = SongAboutModel.shared
    let accent: Color
    let close: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("关于这首歌").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 26, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.6))
                .help("关闭")
                .accessibilityLabel("关闭")
            }
            content
            Spacer(minLength: 0)
        }
        .padding(.top, 14)
        .padding(.horizontal, 22)
        .padding(.bottom, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .leading) { Rectangle().fill(.white.opacity(0.1)).frame(width: 1).padding(.vertical, 8) }
        .onAppear { about.refresh() }
        .onChange(of: model.track?.id) { _, _ in copied = false }
    }

    @ViewBuilder private var content: some View {
        switch about.state {
        case .empty:
            VStack(alignment: .leading, spacing: 12) {
                Text("用几句话介绍歌手、发行、词曲和歌词内容。")
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                Button { about.generate() } label: {
                    Label("生成简介", systemImage: "sparkles").font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14).frame(height: 32)
                        .background(accent.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
                .disabled(model.track == nil)
                Text(SongAboutModel.engines.contains(where: \.1)
                     ? String(localized: "联网查资料，每次不到 0.01 美元。")
                     : String(localized: "没有 OpenRouter key，不联网，可能有误。"))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.4)).fixedSize(horizontal: false, vertical: true)
            }
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(.white)
                Text("正在生成…").font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
            }
        case .done(let info):
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(info.text).font(.system(size: 14)).lineSpacing(5).foregroundStyle(.white.opacity(0.9))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    if !info.sources.isEmpty {
                        // On one line when they fit, else one per line.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) {
                                ForEach(Array(info.sources.enumerated()), id: \.offset) { k, s in
                                    if k > 0 { Text("·").foregroundStyle(.white.opacity(0.3)) }
                                    SourceLink(source: s)
                                }
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(info.sources, id: \.url) { SourceLink(source: $0) }
                            }
                        }
                        .font(.system(size: 11))
                    }
                    HStack(spacing: 14) {
                        Button("重新生成") { about.generate() }
                        Button(copied ? String(localized: "已复制") : String(localized: "复制")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(info.text, forType: .string)
                            copied = true
                        }
                    }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(accent.opacity(0.9))
                }
            }
            .scrollIndicators(.never)
        case .failed(let message):
            Text(message).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button("再试一次") { about.generate() }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(accent)
        }
    }

}

/// A page the introduction drew on: its site in light small text, underlined under the pointer.
private struct SourceLink: View {
    let source: AITranslator.Source
    @State private var hovering = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(source.url) } label: {
            Text(verbatim: source.url.host()?.replacingOccurrences(of: "www.", with: "") ?? source.title)
                .underline(hovering)
                .foregroundStyle(.white.opacity(hovering ? 0.7 : 0.42))
                .lineLimit(1)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerStyle(.link)
        .help(source.title)
    }
}
