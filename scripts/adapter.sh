#!/bin/sh
# 编译 mediaremote-adapter（BSD-3-Clause）：macOS 15.4+ 读取「正在播放」（包括浏览器）要靠它。
# Xcode 编译前会自动调用；已经编译过就直接跳过。
set -e
cd "$(dirname "$0")/.."
ADAPTER=build/vendor/mediaremote-adapter
REV=0e82bf1c44ec39554fbfc402ec88a48c6ae2a0fd
[ -d "$ADAPTER/build/MediaRemoteAdapter.framework" ] && exit 0
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v cmake >/dev/null || { echo "error: 需要 cmake：brew install cmake"; exit 1; }
rm -rf "$ADAPTER" && mkdir -p build/vendor
git clone -q https://github.com/ungive/mediaremote-adapter.git "$ADAPTER"
git -C "$ADAPTER" checkout -q "$REV"
cd "$ADAPTER" && mkdir -p build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" >/dev/null
cmake --build . -j8 >/dev/null
