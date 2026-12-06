#!/bin/bash
# 把 Resources/AppIcon 下的浅色/深色两张 1024 图编成 Assets.car（含深色变体）。
#
# 两个坑都踩过了，别改回去：
# 1) 不能用「散装 PNG + CFBundleIconFiles」：那种写法只能声明一套图标，
#    iPadOS 18 以后深色模式会把浅色图垫在深色底板上 —— 壁纸上那圈黑边就是这么来的。
# 2) 必须用「单尺寸 1024 + idiom universal/platform ios」的现代格式。
#    传统逐尺寸（20/29/40/76…）再挂 appearances 的写法，actool 会静默丢掉深色变体，
#    编出来的 Assets.car 里根本没有 UIAppearanceDark 这一档。
#
# 用法：make_appicon.sh <app 目录> <iphoneos|iphonesimulator> <最低系统版本> <partial-plist 输出路径>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$1"
PLATFORM="$2"
MIN_VERSION="${3:-17.0}"
PARTIAL="$4"

LIGHT="$ROOT/Resources/AppIcon/AppIcon-1024.png"
DARK="$ROOT/Resources/AppIcon/AppIcon-1024-dark.png"
[ -f "$LIGHT" ] || { echo "缺少浅色图标：$LIGHT"; exit 1; }

WORK="$(mktemp -d)"
# KEEP_WORK=1 保留中间目录，排查 actool 到底编进了哪些图；VERBOSE=1 打印完整输出。
if [ "${KEEP_WORK:-0}" = "1" ]; then
  echo "中间目录：$WORK"
else
  trap 'rm -rf "$WORK"' EXIT
fi

SET="$WORK/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$SET"
cp "$LIGHT" "$SET/icon-1024.png"

cat > "$WORK/Assets.xcassets/Contents.json" <<'JSON'
{ "info" : { "author" : "xcode", "version" : 1 } }
JSON

if [ -f "$DARK" ]; then
  cp "$DARK" "$SET/icon-1024-dark.png"
  cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
    { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "filename" : "icon-1024-dark.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
else
  # 只有浅色图时退回单张，系统自己给深色模式做降亮处理。
  cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
fi

mkdir -p "$APP"
xcrun actool "$WORK/Assets.xcassets" \
  --compile "$APP" \
  --platform "$PLATFORM" \
  --minimum-deployment-target "$MIN_VERSION" \
  --target-device ipad \
  --app-icon AppIcon \
  --compress-pngs \
  --output-partial-info-plist "$PARTIAL" \
  --output-format human-readable-text > "$WORK/actool.log" 2>&1 || true

if [ "${VERBOSE:-0}" = "1" ]; then
  cat "$WORK/actool.log"
else
  grep -viE "^$|^ *$" "$WORK/actool.log" | tail -5 || true
fi

[ -f "$APP/Assets.car" ] || { echo "actool 没有产出 Assets.car"; exit 1; }

# 编完自查：深色变体必须在。少了就报错，别让一个「看着正常其实没有深色图」的包流出去。
if [ -f "$DARK" ]; then
  if ! xcrun assetutil --info "$APP/Assets.car" 2>/dev/null | grep -q "UIAppearanceDark"; then
    echo "Assets.car 里没有深色变体（UIAppearanceDark），检查 Contents.json 是否被改回逐尺寸写法"
    exit 1
  fi
fi
