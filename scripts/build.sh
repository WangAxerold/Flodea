#!/bin/bash
# [INPUT]: Package.swift 的三个目标 · scripts/bundle.sh（应用包怎么摆）· version.yaml · 签名身份：环境变量 SIGN_IDENTITY > 钥匙串里第一张 Apple Development 证书 > 临时签名（-）
# [OUTPUT]: 开发版 ~/Applications/Flodea Dev.app（com.axe.flodea.dev，已签名，带 skill；也带着 Sparkle.framework，但开发版不检查更新、Info.plist 里没有更新源；带 -DDEV_HOOKS 编：启动时给 FLODEA_DEV_OPEN_SETTINGS=1 就打开设置窗口，实测用，正式版没有）· ~/.local/bin/flodea-dev 命令行
# [POS]: 开发版的构建与安装入口。开发版是另一个 App：自己的数据目录指针（~/.config/flodea-dev/root）、日志、偏好、命令行名字，
#        默认快捷键 ⌃⇧⌘I / ⌃⇧⌘0，不开机启动；和正式版同时开着互不干扰。
#        这个脚本绝不碰正式版：/Applications/Flodea.app、~/.local/bin/flodea、正式版的进程。正式版只经 release.sh → install-release.sh
#        用固定的开发证书签名，开发版的辅助功能授权在重新构建后不丢；钥匙串里一张证书都没有也能构建：退回临时签名（-），
#        这时每次重新构建后系统都当它是新程序，辅助功能要重新勾一次。不需要任何密钥或凭据（只要能联网，从 GitHub 解析 Sparkle）
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
#
# 用法：scripts/build.sh          构建 + 安装开发版 + 重启开发版
#       scripts/build.sh --test   先跑单测，过了再构建安装
#       SIGN_IDENTITY=<证书的名字或 SHA-1> scripts/build.sh   指定用哪张证书签；SIGN_IDENTITY=- 强制临时签名
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/bundle.sh"
APP="$HOME/Applications/Flodea Dev.app"
STAGE="$ROOT/build/Flodea Dev.app"
VERSION="$(awk '/^version:/ {print $2}' "$ROOT/version.yaml")"
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
if [ -z "$IDENTITY" ]; then
  IDENTITY=-
  echo "钥匙串里没有 Apple Development 证书，改用临时签名（-）：能用，但每次重新构建后要在「系统设置 → 隐私与安全性 → 辅助功能」里重新勾一次 Flodea Dev"
  echo "No Apple Development certificate found; signing ad hoc. Flodea Dev works, but you'll need to allow Accessibility again after every rebuild."
fi

cd "$ROOT"
if [ "${1:-}" = "--test" ]; then
  RESULT="$(swift test 2>&1 || true)"
  echo "$RESULT" | grep -E 'Test run with|error:' || true
  if echo "$RESULT" | grep -qE '✘|error:'; then echo "单测没过，不装"; exit 1; fi
fi
# 开发版带 -DDEV_HOOKS：只给实测用的启动口子（FLODEA_DEV_OPEN_SETTINGS=1 打开设置）编进开发版；release.sh 的通用二进制在另一个构建目录、不带它，出包时核对
DEV_BUILD=(-c release -Xswiftc -DDEV_HOOKS)
swift build "${DEV_BUILD[@]}" 2>&1 | tail -1
BIN="$(swift build "${DEV_BUILD[@]}" --show-bin-path)"

assemble "$BIN" "$STAGE" dev

sign_app "$STAGE" "$IDENTITY"                  # 从里到外签（Sparkle 的辅助程序 → 框架 → 命令行 → 应用包）

# 安装：只停开发版（进程名 FlodeaDev），换掉，再启动
pkill -x FlodeaDev 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$APP"
cp -R "$STAGE" "$APP"

# 数据目录归用户，构建脚本不碰：开发版没有自己的指针时用 ~/Library/Application Support/Flodea Dev/data
mkdir -p "$HOME/.local/bin"
ln -sfn "$APP/Contents/Resources/flodea-cli" "$HOME/.local/bin/flodea-dev"

for _ in 1 2 3 4 5; do open "$APP" 2>/dev/null && break; sleep 1; done
sleep 1
pgrep -x FlodeaDev >/dev/null || { echo "Flodea Dev 没能启动"; exit 1; }
echo "已安装 Flodea Dev $VERSION → $APP"
echo "开发版数据目录 → $(env -u FLODEA_DATA "$APP/Contents/Resources/flodea-cli" root)"
