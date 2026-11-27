#!/bin/bash
# [INPUT]: scripts/bundle.sh（应用包怎么摆 · sign_app · FEED_URL · UPDATE_KEY）· version.yaml（版本号 + 构建号）· CHANGELOG.md（更新说明）
#          · 钥匙串里的 Developer ID Application 证书 · notarytool 的钥匙串凭据（默认名 flodea）· 登录钥匙串里 Sparkle 的更新签名私钥（generate_keys 生成）
#          · Sparkle 自带的 generate_keys / sign_update（swift package resolve 后在 .build/artifacts/sparkle/Sparkle/bin/）
# [OUTPUT]: build/release/Flodea-<版本>.dmg：通用二进制（Apple 芯片 + Intel）、加固签名、已公证并钉好、带 Sparkle 的更新签名和许可声明，可以直接发给别人
#           docs/appcast.xml 里这一版的条目（下载地址指向 GitHub Releases 的 v<版本>）；演练时写到 build/release/appcast.xml，不动要发布的那份
# [POS]: 出正式版安装包的唯一入口。只在本地产出文件：不推送、不建 Release、不上传。不动 /Applications 里正在用的那份，也不碰数据目录；
#        要把这个安装包装成本机日常用的那份，接着跑 scripts/install-release.sh（开发版用 build.sh，是另一个 App）
#        没有 Developer ID 证书时改用开发证书走一遍、跳过公证，产物只用来验证流程，发给别人会被系统拦下
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
#
# 用法：scripts/release.sh                         出正式版
#       CHANNEL=beta scripts/release.sh            出测试版（清单里标 beta 渠道，只有打开「接收测试版」的人收到）
#       NOTARY_PROFILE=<名字> scripts/release.sh    公证凭据不叫 flodea 时
# 公证凭据只需存一次：xcrun notarytool store-credentials flodea --key <.p8> --key-id <ID> --issuer <ID>
# 每出一个安装包先把 version.yaml 的 build 加一（只增不减），不然这里拒绝出包
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/bundle.sh"
VERSION="$(awk '/^version:/ {print $2}' "$ROOT/version.yaml")"
BUILD="$(awk '/^build:/ {print $2}' "$ROOT/version.yaml")"
CHANNEL="${CHANNEL:-}"
OUT="$ROOT/build/release"
STAGE="$OUT/Flodea.app"
DMG="$OUT/Flodea-$VERSION.dmg"
TOOLS="$ROOT/.build/artifacts/sparkle/Sparkle/bin"
case "$CHANNEL" in ""|beta) ;; *) echo "CHANNEL 只能是 beta 或不给"; exit 1 ;; esac

identity() { security find-identity -v -p codesigning | awk -v kind="$1" '$0 ~ kind {print $2; exit}'; }
IDENTITY="$(identity 'Developer ID Application')"
REAL=1
if [ -z "$IDENTITY" ]; then
  REAL=
  IDENTITY="$(identity 'Apple Development')"
  [ -n "$IDENTITY" ] || { echo "钥匙串里没有可用的签名证书"; exit 1; }
  echo "没有 Developer ID Application 证书：这次只是演练，用开发证书签名、不公证；清单写到 build/release/appcast.xml，不动 docs/appcast.xml"
fi
APPCAST="$ROOT/docs/appcast.xml"
if [ -z "$REAL" ]; then mkdir -p "$OUT"; cp "$ROOT/docs/appcast.xml" "$OUT/appcast.xml"; APPCAST="$OUT/appcast.xml"; fi

cd "$ROOT"
swift package resolve >/dev/null
# 出包前先拦两件不报错就会坏掉的事：私钥和包里的公钥对不上（发出去的更新谁都装不上）· 构建号没加（Sparkle 认为不是新版本）
[ "$("$TOOLS/generate_keys" -p 2>/dev/null)" = "$UPDATE_KEY" ] \
  || { echo "登录钥匙串里 Sparkle 的更新签名私钥和 bundle.sh 的 UPDATE_KEY 对不上（或者没有私钥），不出包"; exit 1; }
swift "$ROOT/scripts/updates/appcast.swift" check "$APPCAST" "$VERSION" "$BUILD"

swift test 2>&1 | grep -E 'Test run with' || { echo "单测没过，不出包"; exit 1; }
swift build -c release --arch arm64 --arch x86_64 2>&1 | tail -1
assemble "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)" "$STAGE" release
[ "$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$STAGE/Contents/Info.plist")" = "$FEED_URL" ] || { echo "包里的更新源不对"; exit 1; }
# 分发 Sparkle 的二进制要带着它的许可声明（MIT）：包里没有就不出包。声明和钉死的版本对不对得上由单测 NoticesTests 管
for f in LICENSE THIRD_PARTY_NOTICES.md; do [ -s "$STAGE/Contents/Resources/$f" ] || { echo "包里缺 $f（许可声明），不出包"; exit 1; }; done
# 更新演练的开关只许编进试用副本（-DUPDATE_TRIAL）。名字要长过 15 个字节：更短的 Swift 字符串直接编进指令里，grep 看不见；C 语系才能在二进制里搜
! LC_ALL=C grep -qa FLODEA_TRIAL_CHECK_NOW "$STAGE/Contents/MacOS/Flodea" || { echo "正式版的程序里编进了更新演练的开关（UPDATE_TRIAL），不出包"; exit 1; }
# 开发版的实测口子（-DDEV_HOOKS，build.sh 才带）同样不许进正式版
! LC_ALL=C grep -qa FLODEA_DEV_OPEN_SETTINGS "$STAGE/Contents/MacOS/Flodea" || { echo "正式版的程序里编进了开发版的实测口子（DEV_HOOKS），不出包"; exit 1; }

# 加固运行时是公证的前提；时间戳要联网，演练时不打
TIMESTAMP="$REAL" sign_app "$STAGE" "$IDENTITY" release

# 安装包：打开后把 Flodea 拖进旁边的「应用程序」。自动更新也直接用这个文件
TRAY="$(mktemp -d)"; trap 'rm -rf "$TRAY"' EXIT
ditto "$STAGE" "$TRAY/Flodea.app"
ln -s /Applications "$TRAY/Applications"
hdiutil create -quiet -volname "Flodea $VERSION" -srcfolder "$TRAY" -ov -format UDZO "$DMG"
codesign --force ${REAL:+--timestamp} --sign "$IDENTITY" "$DMG"

if [ -n "$REAL" ]; then
  xcrun notarytool submit "$DMG" --keychain-profile "${NOTARY_PROFILE:-flodea}" --wait
  xcrun stapler staple "$DMG"
  spctl -a -t open --context context:primary-signature -vv "$DMG"       # 系统门禁放不放行，以这一行为准
fi

# 更新签名要签最终的文件（公证钉好之后）。私钥只在钥匙串里，第一次用时系统可能问要不要允许 sign_update 读它
SIGNATURE="$("$TOOLS/sign_update" -p "$DMG")"
"$TOOLS/sign_update" --verify "$DMG" "$SIGNATURE" >/dev/null || { echo "更新签名自己验不过"; exit 1; }
swift "$ROOT/scripts/updates/appcast.swift" write "$APPCAST" "$VERSION" "$BUILD" \
  "https://github.com/WangAxerold/Flodea/releases/download/v$VERSION/Flodea-$VERSION.dmg" \
  "$(stat -f%z "$DMG")" "$SIGNATURE" "${CHANNEL:--}" "$ROOT/CHANGELOG.md"

if [ -n "$REAL" ]; then
  echo "可以发出去了 → $DMG"
  echo "发布顺序：先建 GitHub Release v$VERSION 并传上这个 .dmg，再提交推送 docs/appcast.xml（清单先上线的话，用户会下载到 404）"
else
  echo "演练产物（发给别人会被系统拦下，本机可以用 scripts/install-release.sh 装上）→ $DMG · 演练清单 → $APPCAST"
fi
