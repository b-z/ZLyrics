#!/bin/sh
# 用法：scripts/build.sh [Debug|Release]（默认 Debug）
# 产物：build/Build/Products/<配置>/ZLyrics.app；Release 另外生成 ZLyrics-<版本>.zip
set -e
CONFIG="${1:-Debug}"
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
xcodegen generate --quiet
scripts/adapter.sh
xcodebuild -project ZLyrics.xcodeproj -scheme ZLyrics -configuration "$CONFIG" \
  -derivedDataPath build ARCHS='$(ARCHS_STANDARD)' ONLY_ACTIVE_ARCH=NO build | grep -E "error:|warning: .*ZLyrics/|BUILD (SUCCEEDED|FAILED)" || true
APP="build/Build/Products/$CONFIG/ZLyrics.app"
[ -d "$APP" ] || exit 1
codesign --force --deep -s - "$APP"
if [ "$CONFIG" = Release ]; then
  VER=$(defaults read "$PWD/$APP/Contents/Info" CFBundleShortVersionString)
  (cd "build/Build/Products/$CONFIG" && rm -f "ZLyrics-$VER.zip" && ditto -c -k --keepParent ZLyrics.app "ZLyrics-$VER.zip")
  echo "完成：$APP 和 build/Build/Products/$CONFIG/ZLyrics-$VER.zip"
else
  echo "完成：$APP"
fi
