# ZLyrics

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL_2.0-brightgreen.svg)](LICENSE) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-db61a2?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/b-z)

免费、开源的 Mac 桌面歌词。不管用哪个播放器，正在唱的那一句都会浮在所有窗口上方；外语歌还能配上中文翻译。

**[下载 ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)** · [网站](https://zlyrics.pages.dev) · [赞助作者](#赞助)

![歌词和中文翻译浮在桌面的窗口上方](docs/images/desktop.jpg)

## 功能

### 不挑播放器

Apple Music、Spotify、浏览器里的 YouTube Music 都能用。播放器放歌时会把歌名、歌手和进度交给 macOS（控制中心里的「正在播放」），ZLyrics 读这份信息，去网上找歌词，再按进度一句句显示。不用为每个播放器单独适配，也不录音、不读音频。

### AI 歌词翻译

在设置里填上 Groq 或 OpenRouter 的 API key（都能免费注册），外语歌词会自动翻成中文，和原文一起显示。歌词自带人工翻译时优先用人工翻译；每次翻译都存成一个版本，可以换回旧的或逐句修改。不想注册的话，可以复制一段提示词给 ChatGPT，再把回答贴回来。

<img src="docs/images/float-en.png" width="565" alt="英文歌词下方显示中文翻译">

### 注音、罗马音和粤拼

日文歌可以在汉字上方标假名，日语和韩语歌可以显示罗马音，粤语歌可以在每个字上方标粤拼。每一项都能单独开关。

<img src="docs/images/float-ja.png" width="308" alt="日文注音和罗马音"> <img src="docs/images/float-ko.png" width="310" alt="韩文罗马音"> <img src="docs/images/float-yue.png" width="315" alt="粤拼">

### 歌词页和菜单栏

想看整首歌时打开歌词页；菜单栏里可以切换显示方式、调整歌词快慢、换一份歌词。

| 歌词页 | 菜单栏 |
|---|---|
| ![歌词页](docs/images/lyrics-window.jpg) | ![菜单栏](docs/images/menu.jpg) |

### 其他

- 歌词不对时，「歌词搜索」列出候选和匹配分，点一下预览，双击换上；「歌词对时」（⇧⌘J）按空格跟唱就能对齐
- 桌面歌词有几种文字样式（毛玻璃底、字幕条、描边等），主题色可以跟随专辑封面；可以锁定，让鼠标穿透
- 设置里可以导出歌词和全部译文，换电脑后导入（合并，不覆盖）

## 安装

需要 macOS 15 或更新版本。

1. 下载 [ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)，解压，把 ZLyrics 拖进「应用程序」。
2. 第一次打开时，macOS 会提示无法验证开发者，因为这个 app 没有做付费签名。到「系统设置 › 隐私与安全性」，点「仍要打开」。也可以在终端运行：

   ```bash
   xattr -dr com.apple.quarantine /Applications/ZLyrics.app
   ```

3. 菜单栏会出现 ZLyrics 的图标，按引导完成设置。

自己编译：

```bash
brew install xcodegen cmake
scripts/build.sh Release
```

生成的 `build/Build/Products/Release/ZLyrics.app` 拖进「应用程序」即可。

## AI 翻译

到「设置 › 翻译」填自己的 API key（Groq、OpenRouter 都填或只填一个），点「保存并测试」。

先用免费渠道，按顺序试：

| 渠道 | 默认模型 | 额度 |
|---|---|---|
| Groq | `qwen/qwen3.8-27b` | 免费档每天约 1000 次，一首歌一次 |
| OpenRouter | `nvidia/nemotron-3-ultra-550b-a55b:free` → `baidu/ernie-5.5-flash-preview:free` → `google/gemma-4-31b-it:free` | 累计充值不到 10 美元每天 50 次，满 10 美元每天 1000 次 |

免费的都失败时，弹窗问你是否用付费模型（默认 OpenRouter 的 `google/gemma-4-31b-it`），写明预计费用（偏高估，实际一首约 0.05 日元）；也可以选本机翻译或这次不翻译。

模型名可以改，多个用逗号隔开作为备选。key 存在 `~/Library/Application Support/ZLyrics/keys.json`（只有本人可读）。

## 换电脑

设置 →「导入导出」：导出一个 zip（全部歌词、所有译文版本、「不显示歌词」「粤语歌」标记），在新 Mac 上导入。导入是合并：本机没有的歌词加进来，已有的不动；译文版本两边都保留，同一版本只留一份，正在使用的仍是本机选的那个。API key 不会导出。

## 歌词存在哪

`~/Music/ZLyrics/歌名 - 歌手.lrcx`（里面是正在用的译文）；所有译文版本在 `~/Library/Application Support/ZLyrics/translations/歌名 - 歌手.json`。LyricsX 留在 `~/Music/LyricsX` 里的歌词和译文会直接读取，不用迁移。

## 开发

- `scripts/build.sh [Debug|Release]`：生成 Xcode 工程（xcodegen）、编译 mediaremote-adapter、编译并签名
- 工程文件由 `project.yml` 生成，不入库
- 网站在 `site/`（https://zlyrics.pages.dev ）：`npx wrangler@4 pages deploy site --project-name zlyrics --branch main`
- 调试（只编进 Debug 版本，`scripts/build.sh` 不带参数即可）：`ZL_DIAG_DEMO=en|ja|ko|zh|yue` 播放一首编出来的演示歌（README 和网站截图用，不读写真实歌词库）；`ZL_DIAG_MENU=1` 把菜单栏面板放进普通窗口截图；`ZL_DIAG_DIR=<目录>` 每 3 秒把状态和窗口截图写到该目录；`ZL_DIAG_OPEN=1` 启动时打开所有窗口；`ZL_DIAG_PAGE=翻译` 设置窗口先打开某一页；`ZL_DIAG_PROVIDERS=1` 记录每个歌词来源的结果数；`ZL_DIAG_CANTONESE=1` 把当前中文歌临时当粤语显示；`ZL_DIAG_KARAOKE=1` 渲染卡拉 OK 样例；`ZL_DIAG_ESTIMATE=<lrcx>` 记录付费估价；`ZL_DIAG_STYLES=1` 渲染文字样式对比图；`ZL_DIAG_SEARCH="歌名|歌手"` 用指定歌名搜歌词；`ZL_DIAG_TITLE="歌名|歌手|秒"` 测试原名查找；`ZL_DIAG_VERSIONS=1` 重新翻译后切回最早的版本并改一行再改回（会真的调用翻译）

## 测试

`scripts/test.sh`：韩语发音规则、日文罗马字与注音、译文版本对行、ChatGPT 回答解析、译文平移、备份合并、搜索打分、封面比对、标题行识别。

## 赞助

ZLyrics 是我业余时间做的。如果它让你听歌更开心，欢迎通过 [GitHub Sponsors](https://github.com/sponsors/b-z) 或微信赞赏请我喝杯咖啡。

<img src="Resources/wechat-reward.jpg" width="180" alt="微信赞赏码">

## 致谢与许可

MPL-2.0。歌词搜索用 [LyricsKit](https://github.com/b-z/LyricsKit)，部分代码改编自 [LyricsX](https://github.com/ddddxxx/LyricsX)（ddddxxx，MPL-2.0）；读取「正在播放」用 [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3）；粤拼数据来自 [rime-cantonese](https://github.com/rime/rime-cantonese)（CanCLID，CC BY 4.0），由 `scripts/make-jyutping.py` 生成 `Resources/jyutping.tsv`。
