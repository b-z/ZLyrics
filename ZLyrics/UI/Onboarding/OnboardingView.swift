// ZLyrics · MPL-2.0

import SwiftUI

/// Prototype 08: three steps, under a minute.
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(PrefKey.autoTranslate) private var autoTranslate = true
    @AppStorage(PrefKey.onboarded) private var onboarded = false
    @AppStorage(PrefKey.accent) private var accentHex = "#F2B66D"
    let close: () -> Void

    private var accent: Color { Color(hex: accentHex) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("放一首歌就好").font(.system(size: 26, weight: .bold))
                Text("ZLyrics 会自己找到正在播放的歌和歌词。设置只有三步。")
                    .font(.system(size: 14)).foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 16) {
                step(1, String(localized: "放一首歌"), String(localized: "任何 app 都行：音乐 app、Spotify、浏览器里的音乐网站。不需要选播放器。"), done: model.track != nil) {
                    if let t = model.track {
                        Label("已识别：\(t.appName) · \(t.title)", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12)).foregroundStyle(.green).lineLimit(2)
                    } else {
                        Label("等待播放…", systemImage: "hourglass").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                step(2, String(localized: "把歌词拖到喜欢的位置"), String(localized: "桌面上会出现歌词。按住拖动，停在哪里就留在哪里；字号在设置里调。"), done: model.lyrics != nil) {
                    EmptyView()
                }
                step(3, String(localized: "外语歌要译文吗？"), String(localized: "打开后，外语歌原文下面多一行\(TranslationTarget.name)译文。译成哪种语言可以在设置里换，随时可以在菜单栏关掉。"), done: false) {
                    HStack(spacing: 8) {
                        Button("要") { autoTranslate = true; finish() }
                            .buttonStyle(.borderedProminent).tint(accent)
                        Button("不用") { autoTranslate = false; finish() }
                    }
                    .controlSize(.large)
                }
            }
            HStack {
                Text("只读取系统的「正在播放」信息，不录屏，不需要辅助功能权限。")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button("跳过") { finish() }.buttonStyle(.link)
            }
        }
        .padding(32)
        .frame(width: 860)
    }

    private func finish() {
        onboarded = true
        close()
    }

    private func step<Extra: View>(_ n: Int, _ title: String, _ text: String, done: Bool, @ViewBuilder extra: () -> Extra) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Circle().fill(done ? Color.green : accent)
                Image(systemName: done ? "checkmark" : "\(n).circle").opacity(done ? 1 : 0)
                if !done { Text("\(n)").font(.system(size: 13, weight: .bold)) }
            }
            .foregroundStyle(.black)
            .frame(width: 26, height: 26)
            Text(title).font(.system(size: 15, weight: .bold))
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            extra()
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }
}
