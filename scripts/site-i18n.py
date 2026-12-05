#!/usr/bin/env python3
# Makes site/en/index.html and site/ja/index.html from the Chinese page (site/index.html) by
# replacing its text. After editing the Chinese page, add or update the matching pairs below and
# run `python3 scripts/site-i18n.py` from the repository root; a pair that no longer matches stops it.
import sys
src=open('site/index.html').read()
def make(lang, T, out):
    s=src
    for a,b in T:
        assert a in s, (lang, a[:70])
        s=s.replace(a,b)
    open(out,'w').write(s)

SPONSOR_ZH_CARDS='''    <div class="sponsor">
      <div class="card">'''
WECHAT_CARD='''      <div class="card">
        <div class="tile"><img src="/img/wechat-reward.jpg" alt="微信赞赏码"></div>
        <h3>微信赞赏</h3>
      </div>
'''
QR='''    <div class="qr"><img src="/img/wechat-reward.jpg" alt="微信赞赏码">微信赞赏</div>
'''
def common(lang, code, title, desc):
    return [
      ('<html lang="zh-CN">', f'<html lang="{code}">'),
      ('<title>ZLyrics · Mac 桌面歌词</title>', f'<title>{title}</title>'),
      ('<meta name="description" content="免费、开源的 Mac 桌面歌词软件。不管用什么播放器，都能检索、匹配对应的歌词。外语歌还能配上中文翻译。">', f'<meta name="description" content="{desc}">'),
      ('<meta property="og:title" content="ZLyrics · Mac 桌面歌词">', f'<meta property="og:title" content="{title}">'),
      ('<meta property="og:description" content="免费、开源的 Mac 桌面歌词软件。不管用什么播放器，都能检索、匹配对应的歌词。外语歌还能配上中文翻译。">', f'<meta property="og:description" content="{desc}">'),
      ('<link rel="canonical" href="https://zlyrics.pages.dev/">', f'<link rel="canonical" href="https://zlyrics.pages.dev/{lang}/">'),
      ('https://zlyrics.pages.dev/img/desktop.jpg', f'https://zlyrics.pages.dev/img/{lang}/desktop.jpg'),
      ('<a href="/" lang="zh" aria-current="page">', '<a href="/" lang="zh">'),
      (f'<a href="/{lang}/" lang="{lang}">', f'<a href="/{lang}/" lang="{lang}" aria-current="page">'),
      ('src="/img/desktop.jpg"', f'src="/img/{lang}/desktop.jpg"'),
      ('src="/img/float-', f'src="/img/{lang}/float-'),
      ('src="/img/lyrics-window.jpg"', f'src="/img/{lang}/lyrics-window.jpg"'),
      ('src="/img/menu.jpg"', f'src="/img/{lang}/menu.jpg"'),
      (WECHAT_CARD, ''),
      (QR, ''),
      ('<div class="sponsor">', '<div class="sponsor single">'),
    ]

EN = common('en','en','ZLyrics · Desktop lyrics for Mac',
  'Free, open-source desktop lyrics for the Mac. Works with any player, and translates lyrics into your language with AI.') + [
  ('>功能</a>','>Features</a>'), ('>安装</a>','>Install</a>'), ('>赞助</a>','>Sponsor</a>'),
  ('<h1>桌面上的歌词，<span>随歌而动</span></h1>','<h1>Lyrics on your desktop,<br><span>line by line</span></h1>'),
  ('<p class="lead">免费、开源的 Mac 桌面歌词软件。不管用什么播放器，都能检索、匹配对应的歌词。外语歌还能配上中文翻译。</p>',
   '<p class="lead">Free, open-source desktop lyrics for the Mac. Whatever player you use, ZLyrics finds the lyrics and shows the line being sung. Songs in other languages can be translated into yours.</p>'),
  ('        下载 ZLyrics\n','        Download ZLyrics\n'),
  (' · macOS 15+ · Apple 芯片 / Intel',' · macOS 15+ · Apple silicon / Intel'),
  ('alt="歌词和中文翻译浮在桌面窗口上方"','alt="A lyric line and its English translation floating above the windows"'),
  ('<h3>任意播放器</h3>','<h3>Any player</h3>'),
  ('<p>读取 macOS「正在播放」里的歌名和进度，自动找歌词。不录音，不碰音频。</p>','<p>ZLyrics reads the song and position from macOS Now Playing and finds the lyrics. It doesn\'t record or touch the audio.</p>'),
  ('alt="">其他</div>','alt="">And more</div>'),
  ('<b>正在播放</b>macOS','<b>Now Playing</b>macOS'),
  ('<b>ZLyrics</b>找歌词','<b>ZLyrics</b>finds lyrics'),
  ('<h3>AI 歌词翻译</h3>','<h3>AI lyrics translation</h3>'),
  ('<p>接入 <b>Groq</b>、<b>OpenRouter</b> 的免费模型，外语歌词自动翻成中文，不挑语种；也可以改成翻成英语、日语等二十多种语言。</p>',
   '<p>Uses free models on <b>Groq</b> and <b>OpenRouter</b> to translate lyrics from any language. Choose from more than twenty target languages.</p>'),
  ('<p class="note">另外，歌词页右侧可以让 AI 用几句话介绍正在放的歌：歌手、发行、词曲和歌词在讲什么。</p>',
   '<p class="note">The lyrics page can also show a short introduction by the AI: the artist, the release, who wrote it and what the lyrics are about.</p>'),
  ('alt="法语歌词和中文翻译"','alt="French lyrics with an English translation"'),
  ('<h3>注音、罗马音、拼音、粤拼</h3>','<h3>Readings to sing along</h3>'),
  ('<p>不会读的歌，也能跟着唱。</p>','<p>Furigana and romaji for Japanese, romanization for Korean, pinyin for Mandarin and Jyutping for Cantonese.</p>'),
  ('alt="日文注音和罗马音"','alt="Japanese with furigana, romaji and an English translation"'),
  ('alt="韩文罗马音"','alt="Korean with romanization"'),
  ('alt="粤语粤拼"','alt="Cantonese with Jyutping"'),
  ('<h2>桌面、歌词页、菜单栏</h2>','<h2>Desktop, lyrics page, menu bar</h2>'),
  ('<p class="sub" style="margin-top:-12px">平时看桌面上的一句，想看整首就打开歌词页，常用操作都在菜单栏。</p>',
   '<p class="sub" style="margin-top:-12px">One line on the desktop, the whole song on the lyrics page, and everyday controls in the menu bar.</p>'),
  ('alt="日文歌的桌面歌词，带假名注音和中文翻译"','alt="Desktop lyrics of a Japanese song with furigana and an English translation"'),
  ('alt="歌词页"','alt="Lyrics page"'), ('alt="菜单栏"','alt="Menu bar"'),
  ('<h2>安装</h2>','<h2>Install</h2>'),
  ('">下载</a>、解压，拖进「应用程序」。</li>','">Download</a>, unzip, and drag it into Applications.</li>'),
  ('<li>打开 ZLyrics，菜单栏会出现它的图标，按引导完成设置。</li>','<li>Open ZLyrics. Its icon appears in the menu bar; follow the short setup.</li>'),
  ('<h2>赞助作者</h2>','<h2>Sponsor</h2>'),
  ('<p class="sub">觉得好用，就请我喝杯咖啡吧。</p>','<p class="sub">I make ZLyrics in my spare time. If you like it, you can buy me a coffee.</p>'),
  ('>去赞助</a>','>Sponsor</a>'),
  ('>源代码</a>','>Source code</a>'), ('>反馈问题</a>','>Report an issue</a>'), ('>提交 PR</a>','>Pull requests</a>'),
  ('<p>致谢 <a','<p>Thanks to <a'),
  ('<h3 id="thanks-title">下载开始了</h3>','<h3 id="thanks-title">Your download has started</h3>'),
  ('<p>解压后把 ZLyrics 拖进「应用程序」就能用。<br>觉得好用的话，可以请我喝杯咖啡。</p>','<p>Unzip it and drag ZLyrics into Applications.<br>If you like it, you can buy me a coffee.</p>'),
  ('>以后再说</button>','>Maybe later</button>'),
  ('float-ja.png" style="width:308px"','float-ja.png" style="width:317px"'),
  ('float-yue.png" style="width:315px"','float-yue.png" style="width:321px"'),
  ('float-ja-plain.png" style="width:377px"','float-ja-plain.png" style="width:387px"'),
]

JA = common('ja','ja','ZLyrics · Mac のデスクトップ歌詞',
  '無料・オープンソースの Mac 用デスクトップ歌詞アプリ。どのプレーヤーでも使え、外国語の歌詞は AI で日本語に翻訳できます。') + [
  ('>功能</a>','>機能</a>'), ('>安装</a>','>インストール</a>'), ('>赞助</a>','>支援</a>'),
  ('<h1>桌面上的歌词，<span>随歌而动</span></h1>','<h1>デスクトップに、<br><span>いま歌われている一行を</span></h1>'),
  ('<p class="lead">免费、开源的 Mac 桌面歌词软件。不管用什么播放器，都能检索、匹配对应的歌词。外语歌还能配上中文翻译。</p>',
   '<p class="lead">無料・オープンソースの Mac 用デスクトップ歌詞アプリ。どのプレーヤーで聴いていても歌詞を探して表示します。外国語の曲には日本語訳も付けられます。</p>'),
  ('        下载 ZLyrics\n','        ZLyrics をダウンロード\n'),
  (' · macOS 15+ · Apple 芯片 / Intel',' · macOS 15 以降 · Apple シリコン / Intel'),
  ('alt="歌词和中文翻译浮在桌面窗口上方"','alt="歌詞と日本語訳がウィンドウの上に浮かんでいる"'),
  ('<h3>任意播放器</h3>','<h3>どのプレーヤーでも</h3>'),
  ('<p>读取 macOS「正在播放」里的歌名和进度，自动找歌词。不录音，不碰音频。</p>','<p>macOS の「再生中」から曲名と再生位置を読み取り、歌詞を自動で探します。録音はせず、音声にも触れません。</p>'),
  ('alt="">其他</div>','alt="">そのほか</div>'),
  ('<b>正在播放</b>macOS','<b>再生中</b>macOS'),
  ('<b>ZLyrics</b>找歌词','<b>ZLyrics</b>歌詞を探す'),
  ('<h3>AI 歌词翻译</h3>','<h3>AI 歌詞翻訳</h3>'),
  ('<p>接入 <b>Groq</b>、<b>OpenRouter</b> 的免费模型，外语歌词自动翻成中文，不挑语种；也可以改成翻成英语、日语等二十多种语言。</p>',
   '<p><b>Groq</b> と <b>OpenRouter</b> の無料モデルで、どの言語の歌詞も日本語に翻訳します。翻訳先は英語・中国語など 20 以上の言語から選べます。</p>'),
  ('<p class="note">另外，歌词页右侧可以让 AI 用几句话介绍正在放的歌：歌手、发行、词曲和歌词在讲什么。</p>',
   '<p class="note">歌詞ページの右側では、AI が再生中の曲を数文で紹介します（アーティスト、リリース、作詞作曲、歌詞の内容）。</p>'),
  ('alt="法语歌词和中文翻译"','alt="フランス語の歌詞と日本語訳"'),
  ('<h3>注音、罗马音、拼音、粤拼</h3>','<h3>読み方も表示</h3>'),
  ('<p>不会读的歌，也能跟着唱。</p>','<p>日本語のふりがなとローマ字、韓国語のローマ字、中国語のピンイン、広東語の粤拼。知らない言語の歌も一緒に歌えます。</p>'),
  ('alt="日文注音和罗马音"','alt="日本語のふりがなとローマ字"'),
  ('alt="韩文罗马音"','alt="韓国語のローマ字と日本語訳"'),
  ('alt="粤语粤拼"','alt="広東語の粤拼と日本語訳"'),
  ('<h2>桌面、歌词页、菜单栏</h2>','<h2>デスクトップ、歌詞ページ、メニューバー</h2>'),
  ('<p class="sub" style="margin-top:-12px">平时看桌面上的一句，想看整首就打开歌词页，常用操作都在菜单栏。</p>',
   '<p class="sub" style="margin-top:-12px">ふだんはデスクトップの一行、全体を見たいときは歌詞ページ。よく使う操作はメニューバーにまとめました。</p>'),
  ('alt="日文歌的桌面歌词，带假名注音和中文翻译"','alt="日本語の曲のデスクトップ歌詞（ふりがな付き）"'),
  ('alt="歌词页"','alt="歌詞ページ"'), ('alt="菜单栏"','alt="メニューバー"'),
  ('<h2>安装</h2>','<h2>インストール</h2>'),
  ('">下载</a>、解压，拖进「应用程序」。</li>','">ダウンロード</a>して展開し、「アプリケーション」にドラッグします。</li>'),
  ('<li>打开 ZLyrics，菜单栏会出现它的图标，按引导完成设置。</li>','<li>ZLyrics を開くとメニューバーにアイコンが出ます。案内に沿って設定してください。</li>'),
  ('<h2>赞助作者</h2>','<h2>作者を支援</h2>'),
  ('<p class="sub">觉得好用，就请我喝杯咖啡吧。</p>','<p class="sub">ZLyrics は空いた時間に作っています。気に入ったら、コーヒー一杯分の支援をいただけるとうれしいです。</p>'),
  ('>去赞助</a>','>支援する</a>'),
  ('>源代码</a>','>ソースコード</a>'), ('>反馈问题</a>','>不具合の報告</a>'), ('>提交 PR</a>','>プルリクエスト</a>'),
  ('<p>致谢 <a','<p>謝辞 <a'),
  ('<h3 id="thanks-title">下载开始了</h3>','<h3 id="thanks-title">ダウンロードを開始しました</h3>'),
  ('<p>解压后把 ZLyrics 拖进「应用程序」就能用。<br>觉得好用的话，可以请我喝杯咖啡。</p>','<p>展開して ZLyrics を「アプリケーション」にドラッグすれば使えます。<br>気に入ったら、コーヒー一杯分の支援をお願いします。</p>'),
  ('>以后再说</button>','>あとで</button>'),
]
import os
os.makedirs('site/en',exist_ok=True); os.makedirs('site/ja',exist_ok=True)
make('en',EN,'site/en/index.html'); make('ja',JA,'site/ja/index.html')
