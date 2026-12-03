# ZLyrics

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL_2.0-brightgreen.svg)](LICENSE) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-db61a2?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/b-z)

Mac 桌面歌词。正在播放什么歌，就在桌面上显示那句歌词；外语歌同时显示中文译文。

**[下载 ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)** · [网站](https://zlyrics.pages.dev) · [赞助作者](#赞助)

![桌面歌词：日文注音、罗马音和中文译文](docs/images/desktop.jpg)

| 歌词页 | 状态栏菜单 |
|---|---|
| ![歌词页](docs/images/lyrics-window.jpg) | ![状态栏菜单](docs/images/menu.jpg) |

<sub>截图里的歌曲、歌词和封面都是为演示编的。</sub>

## 功能

- 当前一句可选整句高亮或卡拉 OK（随演唱渐变填色，能停在一个字的中间）
- 桌面歌词六种文字样式（毛玻璃底、字幕条、描边、柔光等），在白色窗口和照片上都看得清；设置里每种都有预览
- 主题色可以跟随专辑封面
- 「回到 Chrome」等：一键切回正在放歌的 app，浏览器会切到对应的标签页（第一次会问是否允许控制浏览器）
- 平时只有字，鼠标移上去才出现控制条（上一首 / 播放 / 下一首、对时、歌词搜索、锁定）
- 支持 Apple Music、Spotify、浏览器里的 YouTube Music 等任何「正在播放」的来源
- YouTube Music 只给罗马字歌名时（Ito、Shunkashuutou…），用 iTunes 日区目录找回原名（糸、春夏秋冬…）再搜歌词
- 四种显示风格：简洁、双语、学语言（日文注音 / 罗马音 + 译文）、滚动
- 粤语歌可在每个字上显示粤拼：点歌词上的「粤拼」标记一次，同一歌手的歌以后自动显示
- 歌词不对时，「歌词搜索」列出所有候选和匹配分（歌名、歌手、时长各占多少分），点一下在右边预览，双击或「使用这份歌词」换上（可改歌名、歌手重新搜）
- 「歌词对时」（⇧⌘J）：按空格跟唱，或拖滑块整体提前 / 推后
- 译文优先用歌词来源自带的人工翻译；没有时用 AI（Groq / OpenRouter 上的开源模型），再不行用 macOS 本机翻译
- 「管理译文」（⇧⌘T）：重新翻译（可指定渠道），每次结果都留成一个版本，随时换回旧版；逐句改译文；AI 译文错行时，右键「从这句起，译文下移一行 / 上移一行」
- 没有 API key 也能翻译：「用 ChatGPT 等自己翻译」复制一段 prompt，把回答贴回来就能用
- 日语、韩语可显示罗马音（各自单独开关）；韩语按实际发音标注（십육 → simnyuk），日语助词读作 wa / e / o
- 专辑封面：在 iTunes 目录里找和播放器封面一致的那一版，换成 1000 px 高清图

## 安装

需要 macOS 15 以上（本机翻译需要 macOS 26）。

1. 下载 [ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)，解压，把 ZLyrics 拖进「应用程序」。
2. 第一次打开时 macOS 会说「无法验证开发者」（这个 app 没有付费签名）：到「系统设置 › 隐私与安全性」，在下面点「仍要打开」。也可以在终端运行：

   ```bash
   xattr -dr com.apple.quarantine /Applications/ZLyrics.app
   ```

3. 打开后菜单栏出现图标，并显示三步引导。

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
- 调试（只编进 Debug 版本，`scripts/build.sh` 不带参数即可）：`ZL_DIAG_DEMO=1` 播放一首编出来的演示歌（README 和网站截图用，不读写真实歌词库）；`ZL_DIAG_MENU=1` 把菜单栏面板放进普通窗口截图；`ZL_DIAG_DIR=<目录>` 每 3 秒把状态和窗口截图写到该目录；`ZL_DIAG_OPEN=1` 启动时打开所有窗口；`ZL_DIAG_PAGE=翻译` 设置窗口先打开某一页；`ZL_DIAG_PROVIDERS=1` 记录每个歌词来源的结果数；`ZL_DIAG_CANTONESE=1` 把当前中文歌临时当粤语显示；`ZL_DIAG_KARAOKE=1` 渲染卡拉 OK 样例；`ZL_DIAG_ESTIMATE=<lrcx>` 记录付费估价；`ZL_DIAG_STYLES=1` 渲染文字样式对比图；`ZL_DIAG_SEARCH="歌名|歌手"` 用指定歌名搜歌词；`ZL_DIAG_TITLE="歌名|歌手|秒"` 测试原名查找；`ZL_DIAG_VERSIONS=1` 重新翻译后切回最早的版本并改一行再改回（会真的调用翻译）

## 测试

`scripts/test.sh`：韩语发音规则、日文罗马字与注音、译文版本对行、ChatGPT 回答解析、译文平移、备份合并、搜索打分、封面比对、标题行识别。

## 赞助

ZLyrics 是业余时间做的。如果它让你听歌更开心，可以通过 [GitHub Sponsors](https://github.com/sponsors/b-z) 或微信赞赏支持（app 设置里的「赞助作者」，状态栏菜单里也能直接打开）。

<img src="Resources/wechat-reward.jpg" width="180" alt="微信赞赏码">

## 致谢与许可

MPL-2.0。歌词搜索用 [LyricsKit](https://github.com/b-z/LyricsKit)，部分代码改编自 [LyricsX](https://github.com/ddddxxx/LyricsX)（ddddxxx，MPL-2.0）；读取「正在播放」用 [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3）；粤拼数据来自 [rime-cantonese](https://github.com/rime/rime-cantonese)（CanCLID，CC BY 4.0），由 `scripts/make-jyutping.py` 生成 `Resources/jyutping.tsv`。
