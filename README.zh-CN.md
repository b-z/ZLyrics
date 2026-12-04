# ZLyrics

[English](README.md) · **简体中文** · [日本語](README.ja.md)

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL_2.0-brightgreen.svg)](LICENSE) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-db61a2?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/b-z)

免费、开源的 Mac 桌面歌词软件。不管用什么播放器，都能检索、匹配对应的歌词。外语歌还能配上中文翻译。

**[下载 ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)** · [网站](https://zlyrics.pages.dev) · [赞助作者](#赞助)

![歌词和中文翻译浮在桌面的窗口上方](docs/images/desktop.jpg)

## 功能

**任意播放器**：Apple Music、Spotify、浏览器里的 YouTube Music……读取 macOS「正在播放」里的歌名和进度，自动找歌词。不录音，不碰音频。

**AI 歌词翻译**：接入 Groq、OpenRouter 的免费模型，外语歌词自动翻成中文；也可以在设置里改成英语、日语、韩语、西班牙语等二十多种语言。

<img src="docs/images/float-fr.png" width="461" alt="法语歌词和中文翻译">

**注音、罗马音、拼音、粤拼**：不会读的歌，也能跟着唱。中文歌按普通话标拼音，粤语歌标粤拼。

<img src="docs/images/float-ja.png" width="308" alt="日文注音和罗马音"> <img src="docs/images/float-ko.png" width="310" alt="韩文罗马音"> <img src="docs/images/float-yue.png" width="315" alt="粤语粤拼">

**歌词页和菜单栏**

| 歌词页 | 菜单栏 |
|---|---|
| ![歌词页](docs/images/lyrics-window.jpg) | ![菜单栏](docs/images/menu.jpg) |

另外还有：歌词搜索（候选打分、预览）、歌词对时、多种文字样式、导入导出备份。

界面有简体中文、English、日本語，默认跟随系统，也可以在「设置 › 语言」里换。

## 安装

需要 macOS 15 或更新版本。

1. 下载 [ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)，解压，把 ZLyrics 拖进「应用程序」。
2. 打开 ZLyrics（已经过 Apple 公证，可以直接打开），菜单栏会出现它的图标，按引导完成设置。

自己编译：

```bash
brew install xcodegen cmake
scripts/build.sh Release
```

生成的 `build/Build/Products/Release/ZLyrics.app` 拖进「应用程序」即可。

## AI 翻译

到「设置 › 翻译」填自己的 API key（Groq、OpenRouter 都填或只填一个），点「保存并测试」。翻译成哪种语言在「设置 › 语言」里选，本来就是这种语言的歌不翻译。

先用免费渠道，按顺序试：

| 渠道 | 默认模型 | 额度 |
|---|---|---|
| Groq | `qwen/qwen3.8-27b` | 免费档每天约 1000 次，一首歌一次 |
| OpenRouter | `nvidia/nemotron-3-ultra-550b-a55b:free` → `baidu/ernie-5.5-flash-preview:free` → `google/gemma-4-31b-it:free` | 累计充值不到 10 美元每天 50 次，满 10 美元每天 1000 次 |

免费的都失败时，弹窗问你是否用付费模型（默认 OpenRouter 的 `google/gemma-4-31b-it`），写明预计费用（偏高估，实际一首约 0.05 日元）；也可以选本机翻译或这次不翻译。

模型名可以改，多个用逗号隔开作为备选。key 存在 `~/Library/Application Support/ZLyrics/keys.json`（只有本人可读）。


**关于这首歌**（菜单栏、「…」菜单、歌词页都有入口）：只有点「生成简介」时，AI 才用三到五句话介绍这首歌：歌手、发行时间、词曲作者、背景和歌词在讲什么。填了 OpenRouter key 会先联网查资料（模型免费，搜索每次不到 0.01 美元，从 OpenRouter 余额扣），并列出参考的网页；没有就由免费模型凭记忆写。默认用翻译语言写（「设置 › 语言」可改）。

## 更新

ZLyrics 每天检查一次 GitHub 上有没有新版本（可在「设置 › 关于」关掉）。有新版本时先问你；点「安装并重新打开」会下载、确认是同一个开发者签名的，再替换旧版并重新打开。

## 换电脑

设置 →「导入导出」：导出一个 zip（全部歌词、所有译文版本、「不显示歌词」「粤语歌」标记），在新 Mac 上导入。导入是合并：本机没有的歌词加进来，已有的不动；译文版本两边都保留，同一版本只留一份，正在使用的仍是本机选的那个。API key 不会导出。

## 歌词存在哪

`~/Music/ZLyrics/歌名 - 歌手.lrcx`（里面是正在用的译文）；所有译文版本在 `~/Library/Application Support/ZLyrics/translations/歌名 - 歌手.json`。LyricsX 留在 `~/Music/LyricsX` 里的歌词和译文会直接读取，不用迁移。

## 开发

- `scripts/build.sh [Debug|Release]`：生成 Xcode 工程（xcodegen）、编译 mediaremote-adapter、编译并签名
- `scripts/release.sh`：发版用。构建 Release，用 Developer ID 签名（hardened runtime），交给 Apple 公证并 staple，产物 `build/release/ZLyrics.zip`。第一次用前的准备写在脚本开头
- 工程文件由 `project.yml` 生成，不入库
- 界面文字：代码里写中文（SwiftUI 的字面量，或 `String(localized:)`），中文原文就是键；英文、日文在 `Resources/en.lproj`、`Resources/ja.lproj` 的 `Localizable.strings`。构建后跑 `scripts/l10n-check.py` 列出还没翻译的
- 网站在 `site/`（https://zlyrics.pages.dev ）。英文版 `site/en/`、日文版 `site/ja/` 由 `scripts/site-i18n.py` 从中文页生成，改了中文页就同步改脚本里的对照文字再运行。部署：`npx wrangler@4 pages deploy site --project-name zlyrics --branch main`
- 调试（只编进 Debug 版本，`scripts/build.sh` 不带参数即可）：`ZL_DIAG_DEMO=fr|ja|ko|zh|yue` 播放一首编出来的演示歌（README 和网站截图用，不读写真实歌词库），`ZL_DIAG_DEMO_LINE=<n>` 停在第 n 句（从 0 数）；`ZL_DIAG_HOVER=1` 显示悬停时的面板；`ZL_DIAG_MENU=1` 把菜单栏面板放进普通窗口截图；`ZL_DIAG_DIR=<目录>` 每 3 秒把状态和窗口截图写到该目录；`ZL_DIAG_OPEN=1` 启动时打开所有窗口；`ZL_DIAG_PAGE=翻译` 设置窗口先打开某一页；`ZL_DIAG_PROVIDERS=1` 记录每个歌词来源的结果数；`ZL_DIAG_CANTONESE=1` 把当前中文歌临时当粤语显示；`ZL_DIAG_KARAOKE=1` 渲染卡拉 OK 样例；`ZL_DIAG_ESTIMATE=<lrcx>` 记录付费估价；`ZL_DIAG_STYLES=1` 渲染文字样式对比图；`ZL_DIAG_SEARCH="歌名|歌手"` 用指定歌名搜歌词；`ZL_DIAG_TITLE="歌名|歌手|秒"` 测试原名查找；`ZL_DIAG_VERSIONS=1` 重新翻译后切回最早的版本并改一行再改回；`ZL_DIAG_PROMPT=1` 记录「用 ChatGPT 等自己翻译」复制出去的提示词；`ZL_DIAG_TARGETS=en,ja` 依次切换翻译目标语言，等翻译完记日志，最后恢复原设置（这两个会真的调用翻译）

## 测试

`scripts/test.sh`：韩语发音规则、日文罗马字与注音、译文版本对行、ChatGPT 回答解析、译文平移、备份合并、搜索打分、封面比对、标题行识别。

## 赞助

ZLyrics 是我业余时间做的。如果它让你听歌更开心，欢迎通过 [GitHub Sponsors](https://github.com/sponsors/b-z) 或微信赞赏请我喝杯咖啡。

<img src="Resources/wechat-reward.jpg" width="180" alt="微信赞赏码">

## 致谢与许可

MPL-2.0。歌词搜索用 [LyricsKit](https://github.com/b-z/LyricsKit)，部分代码改编自 [LyricsX](https://github.com/ddddxxx/LyricsX)（ddddxxx，MPL-2.0）；读取「正在播放」用 [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3）；粤拼数据来自 [rime-cantonese](https://github.com/rime/rime-cantonese)（CanCLID，CC BY 4.0），由 `scripts/make-jyutping.py` 生成 `Resources/jyutping.tsv`。
