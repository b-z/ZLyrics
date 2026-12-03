#!/bin/sh
# 发版用：构建 Release，用 Developer ID 签名（hardened runtime），交给 Apple 公证，再打包。
# 用法：scripts/release.sh
# 产物：build/Build/Products/Release/ZLyrics.app 和 build/release/ZLyrics.zip（已公证、已 staple）
#
# 第一次用之前（会员生效后）：
#   1. Xcode › 设置 › 账户 登录开发者账号，「管理证书」里新建 Developer ID Application 证书
#   2. 在 appleid.apple.com 生成一个 App 专用密码，然后运行：
#      xcrun notarytool store-credentials zlyrics --apple-id <Apple ID> --team-id <团队 ID>
#      （按提示粘贴 App 专用密码；密码存在钥匙串里，脚本只用名字 zlyrics）
#
# 环境变量：
#   IDENTITY=<证书名或 SHA-1>  默认自动找 "Developer ID Application"
#   NOTARY_PROFILE=zlyrics     notarytool 钥匙串配置名
#   SKIP_NOTARIZE=1            只签名不公证（试签名流程用）
set -e
cd "$(dirname "$0")/.."
PROFILE="${NOTARY_PROFILE:-zlyrics}"
if [ -z "$IDENTITY" ]; then
  IDENTITY=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')
fi
[ -n "$IDENTITY" ] || { echo "找不到 Developer ID Application 证书：先在 Xcode › 设置 › 账户里生成"; exit 1; }
echo "签名证书：$IDENTITY"

scripts/build.sh Release >/dev/null
APP="build/Build/Products/Release/ZLyrics.app"

# 由内到外签名。Resources 里的 adapter 框架不在 --deep 的范围内，要单独签。
FW="$APP/Contents/Resources/MediaRemoteAdapter.framework"
codesign --force --timestamp --options runtime -s "$IDENTITY" "$FW"
find "$APP/Contents/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) 2>/dev/null | while read -r f; do
  codesign --force --timestamp --options runtime -s "$IDENTITY" "$f"
done
codesign --force --timestamp --options runtime --entitlements ZLyrics/ZLyrics.entitlements -s "$IDENTITY" "$APP"
codesign --verify --strict --deep --verbose=2 "$APP"

OUT=build/release
mkdir -p "$OUT"
rm -f "$OUT/ZLyrics.zip"
ditto -c -k --norsrc --noextattr --noacl --keepParent "$APP" "$OUT/ZLyrics.zip"
if [ "$SKIP_NOTARIZE" = 1 ]; then
  echo "已签名（未公证）：$OUT/ZLyrics.zip"
  exit 0
fi

xcrun notarytool submit "$OUT/ZLyrics.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"
rm -f "$OUT/ZLyrics.zip"
ditto -c -k --norsrc --noextattr --noacl --keepParent "$APP" "$OUT/ZLyrics.zip"
echo "完成：$OUT/ZLyrics.zip（已公证）"
