# ZLyrics

[English](README.md) · [简体中文](README.zh-CN.md) · **日本語**

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL_2.0-brightgreen.svg)](LICENSE) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-db61a2?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/b-z)

無料・オープンソースの Mac 用デスクトップ歌詞アプリです。どのプレーヤーで聴いていても歌詞を探して、いま歌われている一行をウィンドウの上に表示します。外国語の曲には日本語訳も付けられます。

**[ZLyrics.zip をダウンロード](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip)** · [ウェブサイト](https://zlyrics.pages.dev/ja/) · [作者を支援](#支援)

![歌詞と日本語訳がデスクトップのウィンドウの上に浮かんでいる](docs/images/ja/desktop.jpg)

## 機能

**どのプレーヤーでも**：Apple Music、Spotify、ブラウザの YouTube Music……macOS の「再生中」から曲名と再生位置を読み取り、歌詞を自動で探します。録音はせず、音声にも触れません。

**AI 歌詞翻訳**：Groq と OpenRouter の無料モデルを使います。翻訳先は日本語のほか、英語・中国語・韓国語・スペイン語など 20 以上の言語から選べます。

<img src="docs/images/ja/float-fr.png" width="461" alt="フランス語の歌詞と日本語訳">

**読み方の表示**：日本語のふりがなとローマ字、韓国語のローマ字、中国語のピンイン、広東語の粤拼（ジュッピン）。知らない言語の歌も一緒に歌えます。

<img src="docs/images/ja/float-ja.png" width="308" alt="日本語のふりがなとローマ字"> <img src="docs/images/ja/float-ko.png" width="310" alt="韓国語のローマ字と日本語訳"> <img src="docs/images/ja/float-yue.png" width="315" alt="広東語の粤拼と日本語訳">

**歌詞ページとメニューバー**

| 歌詞ページ | メニューバー |
|---|---|
| ![歌詞ページ](docs/images/ja/lyrics-window.jpg) | ![メニューバー](docs/images/ja/menu.jpg) |

ほかに、歌詞検索（候補の採点とプレビュー）、タイミング調整、文字スタイルの切り替え、バックアップの書き出しと読み込みがあります。

表示言語は日本語・English・简体中文。システムの言語に合わせますが、「設定 › 言語」で変えられます。

スクリーンショットの曲・歌詞・ジャケットはデモ用に作ったものです。

## インストール

macOS 15 以降が必要です。

1. [ZLyrics.zip](https://github.com/b-z/ZLyrics/releases/latest/download/ZLyrics.zip) をダウンロードして展開し、ZLyrics を「アプリケーション」にドラッグします。
2. ZLyrics を開きます（Apple の公証済みなので、そのまま開けます）。メニューバーにアイコンが出るので、案内に沿って設定してください。

自分でビルドする場合：

```bash
brew install xcodegen cmake
scripts/build.sh Release
```

できた `build/Build/Products/Release/ZLyrics.app` を「アプリケーション」にドラッグします。

## AI 翻訳

「設定 › 翻訳」で自分の API キー（Groq と OpenRouter のどちらか、または両方）を入力し、「保存してテスト」を押します。翻訳する言語は「設定 › 言語」で選べます。もともとその言語の曲は翻訳しません。

まず無料の窓口を順に試します：

| 窓口 | 既定のモデル | 無料枠 |
|---|---|---|
| Groq | `qwen/qwen3.8-27b` | 無料プランで 1 日約 1,000 回。1 曲 1 回 |
| OpenRouter | `nvidia/nemotron-3-ultra-550b-a55b:free` → `baidu/ernie-5.5-flash-preview:free` → `google/gemma-4-31b-it:free` | 累計チャージが 10 ドル未満なら 1 日 50 回、10 ドル以上なら 1 日 1,000 回 |

無料の窓口がすべて失敗したときは、有料モデル（既定は OpenRouter の `google/gemma-4-31b-it`）を使うかどうかを、見積もり額を添えて聞きます（見積もりは高めです。実際は 1 曲あたり約 0.05 円）。端末内翻訳を使う、今回は翻訳しない、も選べます。

モデル名は変更でき、カンマ区切りで複数書くと予備として順に使います。キーは `~/Library/Application Support/ZLyrics/keys.json`（本人だけが読める）に保存します。

API キーがなくても、プロンプトを ChatGPT などにコピーして、返ってきた答えを貼り付ければ翻訳できます。

**この曲について**（メニューバー、「…」メニュー、歌詞ページから）：「紹介を書く」を押したときだけ、AI がアーティスト、リリース時期、作詞作曲、背景、歌詞の内容を 3〜5 文で紹介します。OpenRouter のキーがあればまずネットで調べ（モデルは無料、検索は 1 回 0.01 ドル未満で OpenRouter の残高から）、参考にしたページも表示します。キーがなければ無料モデルが記憶だけで書きます。言語は既定で翻訳と同じです（「設定 › 言語」）。

## アップデート

ZLyrics は 1 日 1 回、GitHub に新しいバージョンがないか確認します（「設定 › 情報」でオフにできます）。新しいバージョンがあればまず確認し、「インストールして再起動」でダウンロード、同じ開発者の署名であることを確かめてから置き換えて再起動します。

## Mac の買い替え

「設定 › 読み込みと書き出し」で zip を書き出し（すべての歌詞、すべての訳のバージョン、「歌詞を表示しない」「広東語の曲」の印）、新しい Mac で読み込みます。読み込みは統合です：この Mac にない歌詞は追加し、ある歌詞はそのまま。訳のバージョンは両方とも残し（同じものは 1 つに）、使用中の訳はこの Mac で選んでいたものを使います。API キーは書き出しません。

## 歌詞の保存場所

`~/Music/ZLyrics/曲名 - アーティスト.lrcx`（使用中の訳を含む）。すべての訳のバージョンは `~/Library/Application Support/ZLyrics/translations/曲名 - アーティスト.json` にあります。LyricsX が `~/Music/LyricsX` に残した歌詞と訳はそのまま読み込むので、移行は不要です。

## 開発

- `scripts/build.sh [Debug|Release]`：Xcode プロジェクトを生成（xcodegen）し、mediaremote-adapter をビルドしてから、アプリをビルドして署名します
- `scripts/release.sh`：リリース用。Release をビルドし、Developer ID で署名、Apple の公証と staple を行い、`build/release/ZLyrics.zip` を作ります
- 画面の文字はコードに中国語で書き、その中国語がキーになります。英語と日本語は `Resources/en.lproj`・`Resources/ja.lproj` の `Localizable.strings` にあり、ビルド後に `scripts/l10n-check.py` で未翻訳を一覧できます
- ウェブサイトは `site/`（日本語版は `site/ja/`）
- デバッグ用の環境変数とテストは [英語版 README](README.md#development) を見てください

## 支援

ZLyrics は空いた時間に作っています。音楽がもっと楽しくなったら、[GitHub Sponsors](https://github.com/sponsors/b-z) でコーヒー一杯分の支援をいただけるとうれしいです。

## 謝辞とライセンス

MPL-2.0。歌詞検索に [LyricsKit](https://github.com/b-z/LyricsKit) を使い、一部のコードは [LyricsX](https://github.com/ddddxxx/LyricsX)（ddddxxx、MPL-2.0）を元にしています。「再生中」の読み取りに [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3）、粤拼データに [rime-cantonese](https://github.com/rime/rime-cantonese)（CanCLID、CC BY 4.0）を使っています。
