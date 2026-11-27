#!/bin/bash
# [INPUT]: release.sh 出的安装包 build/release/Flodea-<版本>.dmg（或参数给的 .dmg）· scripts/bundle.sh 的 open_windows
# [OUTPUT]: /Applications/Flodea.app（正式版 com.axe.flodea，就是安装包里那一份，一个字节不改）· ~/.local/bin/flodea 指向它 · 重启正式版
# [POS]: 正式版装到本机的唯一入口：本机日常用的那份只装出包流程的产物，不再由 build.sh 直接装。
#        没有 Developer ID 证书时，release.sh 出的是开发证书签的演练包，装上照样能用；证书到了，同一条路装的就是正式签名的包。
#        Flodea 有窗口开着（输入条、浮窗、设置）就不装，免得打断正在打的字。不碰开发版、不碰数据目录和指针
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
#
# 用法：scripts/install-release.sh                 装 build/release/ 里当前版本的安装包
#       scripts/install-release.sh <某个.dmg>      装指定的安装包
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/bundle.sh"
VERSION="$(awk '/^version:/ {print $2}' "$ROOT/version.yaml")"
DMG="${1:-$ROOT/build/release/Flodea-$VERSION.dmg}"
APP="/Applications/Flodea.app"
[ -f "$DMG" ] || { echo "找不到安装包 ${DMG}，先跑 scripts/release.sh"; exit 1; }

if WINDOWS="$(open_windows Flodea)"; then
  echo "⛔️ Flodea 有窗口开着（宽度 ${WINDOWS}），可能正在用：关掉输入条、浮窗和设置后再装"
  exit 3
fi

MOUNT="$(mktemp -d)"
trap 'hdiutil detach -quiet "$MOUNT" 2>/dev/null || true; rmdir "$MOUNT" 2>/dev/null || true' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$MOUNT" "$DMG"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$MOUNT/Flodea.app/Contents/Info.plist")" = "com.axe.flodea" ] \
  || { echo "安装包里的不是正式版（标识不是 com.axe.flodea），不装"; exit 1; }
codesign --verify --strict --deep "$MOUNT/Flodea.app"

# 只停正式版（进程名 Flodea；开发版叫 FlodeaDev，不受影响），换掉，再启动
pkill -x Flodea 2>/dev/null || true
sleep 1
rm -rf "$APP"
ditto "$MOUNT/Flodea.app" "$APP"

mkdir -p "$HOME/.local/bin"
ln -sfn "$APP/Contents/Resources/flodea-cli" "$HOME/.local/bin/flodea"

for _ in 1 2 3 4 5; do open "$APP" 2>/dev/null && break; sleep 1; done
sleep 1
pgrep -x Flodea >/dev/null || { echo "Flodea 没能启动"; exit 1; }
echo "已安装 Flodea $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")（来自 $(basename "$DMG")）→ $APP"
echo "签名 → $(codesign -dvv "$APP" 2>&1 | awk -F= '/^Authority=/ {print $2; exit}')"
echo "数据目录 → $(env -u FLODEA_DATA "$APP/Contents/Resources/flodea-cli" root)"
