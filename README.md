# ZLyrics

**English** · [简体中文](README.zh-CN.md) · [日本語](README.ja.md)

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL_2.0-brightgreen.svg)](LICENSE) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-db61a2?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/b-z)

Free, open-source desktop lyrics for the Mac. Whatever player you use, ZLyrics finds the lyrics and shows the line being sung above your windows. Songs in other languages can be translated into yours.

**[Download ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)** · [Website](https://zlyrics.pages.dev/en/) · [Sponsor](#sponsor)

![A lyric line and its English translation floating above the windows on the desktop](docs/images/en/desktop.jpg)

## Features

**Any player**: Apple Music, Spotify, YouTube Music in a browser… ZLyrics reads the song title and position from macOS's Now Playing and looks up the lyrics. It doesn't record or touch the audio.

**AI lyrics translation**: uses free models on Groq and OpenRouter. Choose from more than twenty target languages, including English, Japanese, Korean, Spanish, French, German and Chinese.

<img src="docs/images/en/float-fr.png" width="461" alt="French lyrics with an English translation">

**Readings to sing along**: furigana and romaji for Japanese, romanization for Korean, pinyin for Mandarin and Jyutping for Cantonese.

<img src="docs/images/en/float-ja.png" width="317" alt="Japanese with furigana, romaji and an English translation"> <img src="docs/images/en/float-ko.png" width="310" alt="Korean with romanization"> <img src="docs/images/en/float-yue.png" width="321" alt="Cantonese with Jyutping">

**Lyrics page and menu bar**

| Lyrics page | Menu bar |
|---|---|
| ![Lyrics page](docs/images/en/lyrics-window.jpg) | ![Menu bar](docs/images/en/menu.jpg) |

Also: lyrics search (scored candidates with preview), timing adjustment, several text styles, and backup export and import.

The interface is in English, Simplified Chinese and Japanese. It follows your system language; change it in Settings › Language.

The songs, lyrics and covers in these screenshots were made up for the demo.

## Install

Requires macOS 15 or later.

1. Download [ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip), unzip it, and drag ZLyrics into Applications.
2. Open ZLyrics (it is notarized by Apple, so it opens normally). Its icon appears in the menu bar; follow the short setup.

To build it yourself:

```bash
brew install xcodegen cmake
scripts/build.sh Release
```

Then drag `build/Build/Products/Release/ZLyrics.app` into Applications.

## AI translation

Go to Settings › Translation, enter your own API key (Groq, OpenRouter, or both) and click Save and Test. Pick the language in Settings › Language › Translate into. Songs already in that language aren't translated.

Free providers are tried first, in this order:

| Provider | Default models | Free quota |
|---|---|---|
| Groq | `qwen/qwen3.8-27b` | About 1,000 requests a day on the free tier; one song is one request |
| OpenRouter | `nvidia/nemotron-3-ultra-550b-a55b:free` → `baidu/ernie-5.5-flash-preview:free` → `google/gemma-4-31b-it:free` | 50 a day until you've added $10 in credit in total, then 1,000 a day |

If all the free ones fail, ZLyrics asks whether to use a paid model (by default OpenRouter's `google/gemma-4-31b-it`) and shows the estimated cost (on the high side; a song actually costs about ¥0.05, a fraction of a US cent). You can also choose on-device translation, or skip it this time.

You can change the model names; separate several with commas to use them as fallbacks. Keys are stored in `~/Library/Application Support/ZLyrics/keys.json`, readable only by you.

Without an API key, you can copy a prompt into ChatGPT or any chatbot and paste the answer back.

**About This Song** (menu bar, the … menu, or the lyrics page): only when you click Write It, the AI writes three to five sentences about the song: the artist, when it came out, who wrote it, its background and what the lyrics are about. With an OpenRouter key it searches the web first (the model is free; the search costs under $0.01, from your OpenRouter credit) and lists the pages it used; otherwise a free model writes from memory. It is written in your translation language by default (Settings › Language).

## Updates

ZLyrics checks GitHub for a new version once a day (turn it off in Settings › About). When there is one, it asks first; Install and Relaunch downloads it, checks that it is signed by the same developer, replaces the app and reopens it.

## Moving to a new Mac

Settings › Backup: export a zip (all lyrics, every translation version, and the "don't show lyrics" and "Cantonese" marks), then import it on the new Mac. Importing merges: lyrics you don't have are added, existing ones stay; translation versions from both sides are kept, duplicates once, and the version in use stays the one this Mac chose. API keys aren't exported.

## Where lyrics are stored

`~/Music/ZLyrics/<title> - <artist>.lrcx` (with the translation in use); every translation version is in `~/Library/Application Support/ZLyrics/translations/<title> - <artist>.json`. Lyrics and translations that LyricsX left in `~/Music/LyricsX` are read directly, no migration needed.

## Development

- `scripts/build.sh [Debug|Release]`: generates the Xcode project (xcodegen), builds mediaremote-adapter, builds and signs the app
- `scripts/release.sh`: for releases. Builds Release, signs with Developer ID (hardened runtime), notarizes and staples, and writes `build/release/ZLyrics.zip`. One-time setup is described at the top of the script
- The Xcode project is generated from `project.yml` and isn't checked in
- Interface text: write it in Chinese in the code (SwiftUI literals or `String(localized:)`); the Chinese text is the key. English and Japanese live in `Localizable.strings` under `Resources/en.lproj` and `Resources/ja.lproj`. After a build, `scripts/l10n-check.py` lists strings still untranslated
- The website is in `site/` (https://zlyrics.pages.dev). The English and Japanese pages (`site/en/`, `site/ja/`) are generated from the Chinese page by `scripts/site-i18n.py`; after changing the Chinese page, update the matching text in the script and run it. Deploy: `npx wrangler@4 pages deploy site --project-name zlyrics --branch main`
- Debug hooks (Debug builds only; `scripts/build.sh` with no argument): `ZL_DIAG_DEMO=fr|ja|ko|zh|yue` plays a made-up demo song (used for the README and website screenshots; never reads or writes the real lyrics library), `ZL_DIAG_DEMO_LINE=<n>` stops at line n (from 0); `ZL_DIAG_HOVER=1` shows the hover controls; `ZL_DIAG_MENU=1` puts the menu bar panel in an ordinary window for screenshots; `ZL_DIAG_DIR=<dir>` writes the state and window snapshots there every 3 seconds; `ZL_DIAG_OPEN=1` opens all windows at launch; `ZL_DIAG_PAGE=翻译` opens a given settings page; `ZL_DIAG_PROVIDERS=1` logs the result count of each lyrics source; `ZL_DIAG_CANTONESE=1` treats the current Chinese song as Cantonese; `ZL_DIAG_KARAOKE=1` renders karaoke samples; `ZL_DIAG_ESTIMATE=<lrcx>` logs the paid cost estimate; `ZL_DIAG_STYLES=1` renders a text style sheet; `ZL_DIAG_SEARCH="title|artist"` searches with the given words; `ZL_DIAG_TITLE="title|artist|seconds"` tests original-title lookup; `ZL_DIAG_VERSIONS=1` retranslates, switches back to the oldest version, edits a line and restores it; `ZL_DIAG_PROMPT=1` logs the prompt that "translate it yourself with ChatGPT" copies; `ZL_DIAG_ABOUT=show|1` opens About This Song (`1` also asks the AI); `ZL_DIAG_TARGETS=en,ja` switches the translation target to each language in turn, waits for the translation and logs it, then restores your setting (both of these really call the translator)

## Tests

`scripts/test.sh`: the About This Song prompt, Korean pronunciation rules, Japanese romaji and furigana, pinyin, translation version line matching, chatbot answer parsing, translation shifting, backup merging, search scoring, cover matching, title line detection.

## Sponsor

I make ZLyrics in my spare time. If it makes listening to music more fun, you can buy me a coffee through [GitHub Sponsors](https://github.com/sponsors/b-z).

## Credits and license

MPL-2.0. Lyrics search uses [LyricsKit](https://github.com/b-z/LyricsKit), and some code is adapted from [LyricsX](https://github.com/ddddxxx/LyricsX) (ddddxxx, MPL-2.0); Now Playing is read with [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD-3); Jyutping data comes from [rime-cantonese](https://github.com/rime/rime-cantonese) (CanCLID, CC BY 4.0), turned into `Resources/jyutping.tsv` by `scripts/make-jyutping.py`.
