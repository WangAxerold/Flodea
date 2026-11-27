#!/bin/bash
# [INPUT]: scripts/bundle.sh（assemble trial · sign_app）· scripts/updates/appcast.swift（写清单）· scripts/updates/press.swift（按试用副本自己窗口里的按钮）
#          · Sparkle 的 sign_update（用登录钥匙串里的更新签名私钥；第一次用时系统可能问要不要允许，那一下由人点）· python3（起本机网页服务）
# [OUTPUT]: 在本机演练一遍自动更新，逐条打印「过 / 没过」和证据，产物与日志留在一个临时目录（结束时打印路径）
# [POS]: 证明自动更新真的能走通的唯一入口。用的是一次性的试用副本 Flodea Update Trial（com.axe.flodea.updatetrial，临时目录、临时数据），
#        更新源是只听 127.0.0.1 的临时网页服务，写在试用副本自己的 Info.plist 里、随签名封死。不碰正式版、开发版、真实数据、真实偏好；
#        跑完删掉试用副本的偏好和日志（日志先拷进临时目录）
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
#
# 用法：scripts/updates/trial.sh                全部场景
#       scripts/updates/trial.sh auto          只跑不用按界面的场景（A–E）
# 场景：A 正式版渠道升级（清单里另有测试版，不该拿）· B 打开「接收测试版」后拿到测试版 · C 安装包改一个字节被拒 · D 换一把密钥签名被拒
#       E 网页服务关掉、更新源连不上：自动检查不出声 · F 清单 404（更新源还没上线）：手动检查给一句人话 · G 从菜单手动检查 → 安装 → Sparkle 自己重开成新版本
#       每个请求带了什么（User-Agent · Accept-Language）记在临时目录的 server.log，结束时列出来
#       F、G 要用户自己点「检查更新…」：这台系统的辅助功能拿不到任何程序的菜单栏图标，所以试用副本另起一个构建目录、带 -DUPDATE_TRIAL 编，
#       启动时给 FLODEA_TRIAL_CHECK_NOW=1 就调一次菜单项的同一个函数（Sparkle 的 checkForUpdates）。正式版的程序里没有这一下（release.sh 核对）。
#       Sparkle 窗口里的按钮由 press.swift 经辅助功能「按下」：只按试用副本自己的窗口，键盘鼠标空闲满 5 秒才动手，先核对它在最前面
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
source "$ROOT/scripts/bundle.sh"
HERE="$ROOT/scripts/updates"
TOOLS="$ROOT/.build/artifacts/sparkle/Sparkle/bin"
ID=com.axe.flodea.updatetrial; EXE=FlodeaUpdateTrial; NAME="Flodea Update Trial"
LOG="$HOME/Library/Logs/$NAME.log"
ONLY="${1:-all}"
T="$(mktemp -d -t flodea-update-trial)"
mkdir -p "$T/data" "$T/feed" "$T/apps" "$T/build" "$T/shots"
PORT="$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
FEED="http://127.0.0.1:$PORT"
IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
APP="$T/apps/$NAME.app"
PASS=0; FAILS=()
SERVER=

say()  { echo "── $*"; }
ok()   { echo "   ✅ $*"; PASS=$((PASS + 1)); }
bad()  { echo "   ❌ $*"; FAILS+=("$*"); }

# 本机网页服务：只听 127.0.0.1，每个请求连同它带的 User-Agent 和 Accept-Language 记进 server.log（看试用副本联网时到底发了什么）
cat > "$T/serve.py" <<'SERVE'
import functools, http.server, sys
class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        sys.stderr.write("%s | User-Agent: %s | Accept-Language: %s\n" % (fmt % args, self.headers.get("User-Agent"), self.headers.get("Accept-Language")))
        sys.stderr.flush()
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), functools.partial(Handler, directory=sys.argv[2])).serve_forever()
SERVE
serve() { [ -n "$SERVER" ] && return; python3 -I "$T/serve.py" "$PORT" "$T/feed" >>"$T/server.log" 2>&1 & SERVER=$!; sleep 1; }
unserve() { [ -n "$SERVER" ] && kill "$SERVER" 2>/dev/null; wait "$SERVER" 2>/dev/null; SERVER=; }
stop() { pkill -x "$EXE" 2>/dev/null; for _ in $(seq 20); do pgrep -x "$EXE" >/dev/null || return 0; sleep 0.5; done; pkill -9 -x "$EXE"; }
finish() {
  stop; unserve
  [ -f "$LOG" ] && mv "$LOG" "$T/trial.log"
  defaults delete "$ID" >/dev/null 2>&1
  rm -f "$HOME/Library/Preferences/$ID.plist"
  [ -f "$T/server.log" ] && { echo "── 试用副本发出的请求（server.log，去重）"; grep -E "GET " "$T/server.log" | sed -E 's/^.*"(GET [^ ]+)[^|]*/   \1 /' | sort -u | head -12; }
  echo; echo "通过 $PASS 项，没过 ${#FAILS[@]} 项"; for f in "${FAILS[@]+"${FAILS[@]}"}"; do echo "  ❌ $f"; done
  echo "产物、清单、日志 → $T"
}
trap finish EXIT

[ -n "$IDENTITY" ] || { echo "找不到 Apple Development 签名证书"; exit 1; }
pgrep -x "$EXE" >/dev/null && { echo "已经有一份试用副本在跑，先关掉"; exit 1; }
rm -f "$LOG"; defaults delete "$ID" >/dev/null 2>&1

# ── 摆试用副本：和正式版同一套组装与加固签名，只是标识、名字不同，更新源指向本机，数据目录指向临时目录 ──
cd "$ROOT"
TRIAL_BUILD=(-c release --scratch-path "$T/swiftbuild" -Xswiftc -DUPDATE_TRIAL)      # 单独的构建目录：带演练开关的程序不落进 .build
swift build "${TRIAL_BUILD[@]}" 2>&1 | tail -1
BIN="$(swift build "${TRIAL_BUILD[@]}" --show-bin-path)"
LC_ALL=C grep -qa FLODEA_TRIAL_CHECK_NOW "$BIN/FlodeaApp" || { echo "试用副本没编进演练开关"; exit 1; }

copy() {                                  # copy <版本号> <构建号> → $T/build/<构建号>/Flodea Update Trial.app
  local stage="$T/build/$2/$NAME.app" plist
  assemble "$BIN" "$stage" trial || exit 1
  plist="$stage/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $1" -c "Set :CFBundleVersion $2" \
    -c "Add :SUFeedURL string $FEED/appcast.xml" \
    -c "Add :LSEnvironment dict" -c "Add :LSEnvironment:FLODEA_DATA string $T/data" "$plist"
  sign_app "$stage" "$IDENTITY" release >/dev/null || exit 1
}
package() {                               # package <构建号> → $T/feed/trial-<构建号>.dmg（和 release.sh 同一种摆法）
  local tray; tray="$(mktemp -d)"
  ditto "$T/build/$1/$NAME.app" "$tray/$NAME.app"; ln -s /Applications "$tray/Applications"
  hdiutil create -quiet -volname "$NAME" -srcfolder "$tray" -ov -format UDZO "$T/feed/trial-$1.dmg"
  codesign --force --sign "$IDENTITY" "$T/feed/trial-$1.dmg"; rm -rf "$tray"
}
feed() {                                  # feed <清单文件名> <版本号> <构建号> <安装包> <签名> [beta|-]
  swift "$HERE/appcast.swift" write "$T/feed/$1" "$2" "$3" "$FEED/$4" "$(stat -f%z "$T/feed/$4")" "$5" "${6:--}" - >/dev/null
}
use() { cp "$T/feed/$1" "$T/feed/appcast.xml"; }

say "摆三份试用副本：1.4.0（构建号 140）· 1.4.1（141）· 1.4.2（142，测试版）"
for v in "1.4.0 140" "1.4.1 141" "1.4.2 142"; do copy $v; done
package 141; package 142
say "给安装包做更新签名（用登录钥匙串里的私钥；系统问要不要允许 sign_update，请点允许）"
SIG141="$("$TOOLS/sign_update" -p "$T/feed/trial-141.dmg")" || { echo "签不了"; exit 1; }
SIG142="$("$TOOLS/sign_update" -p "$T/feed/trial-142.dmg")"
# 改一个字节的安装包（签名照抄好的那份）· 用一把临时生成、用完即删的密钥签的安装包
cp "$T/feed/trial-141.dmg" "$T/feed/tampered-141.dmg"
python3 -I -c 'import sys; p=sys.argv[1]; b=bytearray(open(p,"rb").read()); i=len(b)//2; b[i]^=1; open(p,"wb").write(b)' "$T/feed/tampered-141.dmg"
head -c 32 /dev/urandom | base64 > "$T/wrong.key"
SIGWRONG="$("$TOOLS/sign_update" --ed-key-file "$T/wrong.key" -p "$T/feed/trial-141.dmg")"; rm -f "$T/wrong.key"
feed good.xml     1.4.1 141 trial-141.dmg "$SIG141"
feed good.xml     1.4.2 142 trial-142.dmg "$SIG142" beta
feed tampered.xml 1.4.1 141 tampered-141.dmg "$SIG141"
feed wrongkey.xml 1.4.1 141 trial-141.dmg "$SIGWRONG"
echo "   更新源 ${FEED}（只听 127.0.0.1）· 清单 good / tampered / wrongkey"

# ── 小工具 ──
fresh() {                                 # fresh <构建号>：装一份干净的试用副本，偏好清空
  stop; rm -rf "$APP"; ditto "$T/build/$1/$NAME.app" "$APP"
  defaults delete "$ID" >/dev/null 2>&1; : > "$LOG"
}
launch() {                                # 刚被 Sparkle 换过的应用包，LaunchServices 偶尔回 -600，重试几次
  for _ in 1 2 3 4 5; do
    open -g "$APP" "$@" 2>/dev/null
    for _ in $(seq 10); do pgrep -x "$EXE" >/dev/null && return 0; sleep 0.5; done
  done; return 1
}
check_now() { launch --env FLODEA_TRIAL_CHECK_NOW=1; }    # 等于用户一启动就点了「检查更新…」
installed() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null; }
waitlog() {                               # waitlog <正则> <秒>
  for _ in $(seq $(( $2 * 2 ))); do grep -qE "$1" "$LOG" 2>/dev/null && return 0; sleep 0.5; done; return 1
}
windows() { swift "$HERE/press.swift" windows "$(pgrep -x "$EXE" | head -1)" 2>/dev/null | awk -F'\t' '{split($2,s,"x"); if (s[1]>40 && s[2]>40) n++} END {print n+0}'; }
quit_and_install() {                      # 退出试用副本，等 Sparkle 把下好的新版本换进去
  stop
  for _ in $(seq 60); do [ "$(installed)" = "$1" ] && return 0; sleep 0.5; done; return 1
}
evidence() { grep -E "启动|检查更新|新版本|开始安装|更新出错|没走完|接收测试版|自动更新" "$LOG" | sed 's/^/      日志 /'; }

auto_on() { defaults write "$ID" SUAutomaticallyUpdate -bool YES; }      # 等于用户在 Sparkle 窗口里勾了「以后自动下载安装」

# ── A 正式版渠道：从 1.4.0 升到 1.4.1，清单里的 1.4.2 测试版不该拿 ──
say "A 发现 → 下载 → 校验 → 替换 → 重开（接收测试版关着）"
serve; use good.xml; fresh 140; auto_on; launch
if waitlog "已下载并通过签名校验" 60; then
  grep -q "有新版本 1.4.1" "$LOG" && ok "发现 1.4.1" || bad "没发现 1.4.1"
  grep -q "1.4.2" "$LOG" && bad "接收测试版关着却看到了 1.4.2" || ok "关着接收测试版时没看到测试版 1.4.2"
  quit_and_install 1.4.1 && ok "退出后应用包换成了 1.4.1" || bad "退出后应用包没换（还是 $(installed)）"
  evidence; : > "$LOG"; launch; waitlog "启动 $NAME" 20
  grep -q "启动 $NAME 1.4.1（构建号 141）" "$LOG" && ok "重开后跑的是 1.4.1（构建号 141）" || bad "重开后版本不对"
  codesign --verify --strict --deep "$APP" && ok "换上来的应用包签名完好" || bad "换上来的应用包签名坏了"
else bad "60 秒内没有下载好新版本"; fi
evidence

# ── B 打开接收测试版：从 1.4.1 拿到 1.4.2 测试版 ──
say "B 打开「接收测试版」后看得到测试版"
stop; defaults delete "$ID" >/dev/null 2>&1; auto_on; defaults write "$ID" betaUpdates -bool YES; : > "$LOG"; launch
if waitlog "已下载并通过签名校验" 60; then
  grep -q "有新版本 1.4.2（构建号 142，渠道 beta）" "$LOG" && ok "看到并下载了测试版 1.4.2" || bad "没拿到 1.4.2"
  quit_and_install 1.4.2 && ok "退出后换成了 1.4.2" || bad "没换成 1.4.2"
else bad "60 秒内没有下载好测试版"; fi
evidence

# ── C 改了一个字节的安装包 · D 换了一把密钥签名的安装包：都该被拒，版本不动，也不弹窗 ──
for case in "C tampered.xml 安装包改了一个字节" "D wrongkey.xml 安装包用另一把密钥签名"; do
  set -- $case
  say "$1 $3：应该拒绝"
  use "$2"; fresh 140; auto_on; launch
  if waitlog "检查更新（自动）结束" 60; then
    grep -q "有新版本 1.4.1" "$LOG" && ok "清单读到了 1.4.1" || bad "清单没读到"
    grep -q "已下载并通过签名校验" "$LOG" && bad "竟然通过了校验" || ok "没通过校验，没准备安装"
    grep -qE "没走完：SUSparkleErrorDomain 4005 .*(未正确签名|not properly signed)" "$LOG" && ok "Sparkle 报「未正确签名」（4005）" || bad "日志里没有签名错误"
    [ "$(windows)" = 0 ] && ok "后台检查出错没弹窗" || bad "后台检查出错弹了窗口"
    stop; sleep 2
    [ "$(installed)" = 1.4.0 ] && ok "退出后还是 1.4.0，没被换掉" || bad "被换成了 $(installed)"
  else bad "60 秒内检查没结束"; fi
  evidence
done

# ── E 更新源连不上：后台检查不出声 ──
say "E 更新源连不上，自动检查失败不打扰"
unserve; fresh 140; launch
if waitlog "检查更新（自动）结束" 30; then
  grep -qE "没走完：SUSparkleErrorDomain 2001" "$LOG" && ok "记下了连不上（2001）" || bad "日志里没有连不上"
  sleep 3; [ "$(windows)" = 0 ] && ok "没弹任何窗口" || bad "弹了窗口"
else bad "30 秒内检查没结束"; fi
evidence
stop

[ "$ONLY" = auto ] && exit 0

# ── F 更新源还没上线（网页服务在，清单 404，正是现在 GitHub Pages 没开的样子），手动检查：一句人话 ──
say "F 更新源还没上线（清单 404），从菜单点「检查更新…」"
serve; rm -f "$T/feed/appcast.xml"; fresh 140; defaults write "$ID" SUEnableAutomaticChecks -bool NO; check_now; PID="$(pgrep -x "$EXE" | head -1)"
if waitlog "检查更新（手动）" 20; then
  if waitlog "更新出错（弹给用户看）" 30; then
    sleep 1; swift "$HERE/press.swift" texts "$PID" | tee "$T/F-alert.txt" | sed 's/^/      /'
    WID="$(swift "$HERE/press.swift" windows "$PID" | awk -F'\t' '{split($2,s,"x"); if (s[1]>40 && s[2]>40) {print $1; exit}}')"
    [ -n "$WID" ] && screencapture -x -o -l"$WID" "$T/shots/F-alert.png"
    grep -qE "暂时连不上更新服务器|Can't Reach the Update Server" "$T/F-alert.txt" && ok "弹出的是人话（截图 $T/shots/F-alert.png）" || bad "弹出的不是我们那句"
    swift "$HERE/press.swift" button "$PID" "取消更新" "Cancel Update" "OK" "好" >/dev/null && ok "关掉了提示" || bad "关不掉提示"
  else bad "30 秒内没有出错提示"; fi
else bad "没有开始手动检查"; fi
evidence
stop

# ── G 手动检查 → 安装 → Sparkle 自己退出、替换、重开 ──
say "G 从菜单检查更新，按「安装」，由 Sparkle 重开成新版本"
serve; use good.xml; fresh 140; defaults write "$ID" SUEnableAutomaticChecks -bool NO; check_now; PID="$(pgrep -x "$EXE" | head -1)"
if waitlog "检查更新（手动）" 20 && waitlog "有新版本 1.4.1" 30; then
  sleep 2; swift "$HERE/press.swift" texts "$PID" | tee "$T/G-found.txt" | sed 's/^/      /'
  WID="$(swift "$HERE/press.swift" windows "$PID" | awk -F'\t' '{split($2,s,"x"); if (s[1]>200 && s[2]>100) {print $1; exit}}')"
  [ -n "$WID" ] && screencapture -x -o -l"$WID" "$T/shots/G-found.png"
  swift "$HERE/press.swift" button "$PID" "安装更新" "Install Update" && ok "按下了安装更新"
  # Sparkle 2.10：有时一路下载、校验、退出、替换、重开；有时下载完先摆一个「可以开始安装了」，要再按「安装并重启应用」。两种都接住
  NEW=; PRESSED=
  for _ in $(seq 90); do
    NEW="$(pgrep -x "$EXE" | head -1)"; [ -n "$NEW" ] && [ "$NEW" != "$PID" ] && break
    if [ -z "$PRESSED" ] && [ "$NEW" = "$PID" ] && PRESS_WAIT=0.5 swift "$HERE/press.swift" button "$PID" "安装并重启应用" "Install and Relaunch" >/dev/null 2>&1; then
      PRESSED=1; ok "下载校验完摆出了「可以开始安装了」，按下了安装并重启应用"
    fi
    sleep 0.5
  done
  [ -z "$PRESSED" ] && echo "      （这一次没有出现第二个按钮：按下「安装更新」后一路装完重开）"
  [ -n "${NEW:-}" ] && [ "$NEW" != "$PID" ] && ok "Sparkle 把它重开了（进程 ${PID} → ${NEW}）" || bad "没有重开"
  [ "$(installed)" = 1.4.1 ] && ok "应用包是 1.4.1" || bad "应用包是 $(installed)"
  waitlog "开始安装 1.4.1（已通过签名校验）" 5 && ok "安装前通过了签名校验" || bad "日志里没有校验通过"
  waitlog "启动 $NAME 1.4.1（构建号 141）" 20 && ok "重开后跑的是 1.4.1" || bad "重开后版本不对"
else bad "手动检查没发现 1.4.1"; fi
evidence
