#!/bin/sh
# 跑单元测试：scripts/test.sh
set -e
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
xcodegen generate --quiet
scripts/adapter.sh
xcodebuild test -project ZLyrics.xcodeproj -scheme ZLyrics -configuration Debug -derivedDataPath build 2>&1 | grep -E "error:|failed|Executed .* tests|TEST (SUCCEEDED|FAILED)"
