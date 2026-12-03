# ZLyrics

Mac 桌面歌词。正在播放什么歌，就在桌面上显示那句歌词；外语歌同时显示中文译文。

- 平时只有字，鼠标移上去才出现控制条（上一首 / 播放 / 下一首、对时、换一份歌词、锁定）
- 支持 Apple Music、Spotify、浏览器里的 YouTube Music 等任何「正在播放」的来源
- 四种显示风格：简洁、双语、学语言（日文注音 / 罗马音 + 译文）、滚动
- 粤语歌可在每个字上显示粤拼：点歌词上的「粤拼」标记一次，同一歌手的歌以后自动显示
- 歌词不对时，「换一份」列出所有候选（可改歌名、歌手重新搜），或按空格跟唱对时
- 译文优先用歌词来源自带的人工翻译；没有时用 AI（Groq / OpenRouter 上的开源模型），再不行用 macOS 本机翻译

## 安装

需要 macOS 15 以上（本机翻译需要 macOS 26）。

```bash
brew install xcodegen cmake
scripts/build.sh Release
```

生成的 `build/Build/Products/Release/ZLyrics.app` 拖进「应用程序」即可。第一次打开会在菜单栏出现图标，并显示三步引导。

## AI 翻译

到「设置 › 翻译」选服务、填自己的 API key，点「保存并测试」。

| 服务 | 默认模型 | 费用 |
|---|---|---|
| Groq | `qwen/qwen3.8-27b` | 免费档每天约 1000 次请求，一首歌一次 |
| OpenRouter | 免费模型依次回退：`nvidia/nemotron-3-ultra-550b-a55b:free`, `baidu/ernie-5.5-flash-preview:free`, `google/gemma-4-31b-it:free` | 免费（余额为 0 时每天约 50 次）；充值后可改用付费的 `google/gemma-4-31b-it`，一首歌约 0.05 日元 |

模型名可以改，多个用逗号隔开作为备选；模型下线时换一个即可。key 存在 `~/Library/Application Support/ZLyrics/keys.json`（只有本人可读）。

## 歌词存在哪

`~/Music/ZLyrics/歌名 - 歌手.lrcx`。LyricsX 留在 `~/Music/LyricsX` 里的歌词和译文会直接读取，不用迁移。

## 开发

- `scripts/build.sh [Debug|Release]`：生成 Xcode 工程（xcodegen）、编译 mediaremote-adapter、编译并签名
- 工程文件由 `project.yml` 生成，不入库
- 调试：`ZL_DIAG_DIR=<目录>` 每 3 秒把状态和窗口截图写到该目录；`ZL_DIAG_OPEN=1` 启动时打开所有窗口；`ZL_DIAG_PAGE=翻译` 设置窗口先打开某一页；`ZL_DIAG_PROVIDERS=1` 记录每个歌词来源的结果数；`ZL_DIAG_CANTONESE=1` 把当前中文歌临时当粤语显示

## 致谢与许可

MPL-2.0。歌词搜索用 [LyricsKit](https://github.com/b-z/LyricsKit)，部分代码改编自 [LyricsX](https://github.com/ddddxxx/LyricsX)（ddddxxx，MPL-2.0）；读取「正在播放」用 [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3）；粤拼数据来自 [rime-cantonese](https://github.com/rime/rime-cantonese)（CanCLID，CC BY 4.0），由 `scripts/make-jyutping.py` 生成 `Resources/jyutping.tsv`。
