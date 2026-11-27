#!/bin/zsh
# [INPUT]: .build/debug/FlodeaApp 与 .build/debug/flodea（先 swift build）· scripts/bundle.sh（预览壳怎么摆）· scripts/backdrop.swift
# [OUTPUT]: 起一个预览实例并截它的窗口。用法：DATA=<临时数据目录> scripts/preview.sh <输出.png> [KEY=VALUE ...]
#           KEY=VALUE 是 main.swift 里 PreviewDelegate 认的那些（FLODEA_PREVIEW=panel|bar|settings|onboarding|menu（menu = 菜单栏菜单，键盘鼠标空闲满 3 秒才弹）· PREVIEW_UPDATES=1 设置里摆出「更新」一段 · FLODEA_LANG=en|zh 界面语言（不给就跟系统）· PREVIEW_DARK=1|0 · PREVIEW_LOOK=… 等）
#           BACKDROP=1 先在浮窗的位置垫一块上黑下白的底；BACKDROP=center 垫在屏幕正中（设置窗口和引导）· KEEP=1 截完不关，留着给后台点击用，结束时打印 pid
# [POS]: 界面自检的唯一入口。预览壳由 bundle.sh 现摆（标识 com.axe.flodea.previewapp、进程名 FlodeaPreview），不借、不碰正式版和开发版的应用包；
#        预览实例不注册快捷键、不切到前台、窗口不接键盘、偏好另存一处，和正在用的那份并存
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
set -e
HERE="${0:A:h}"; PROJ="${HERE:h}"
OUT="$1"; shift
# 正式版和开发版各自的真实数据目录，由命令行按 FlodeaCore 的同一套规则算出来；DATA 撞上哪一个都拒绝
REALS=("${(@f)$(env -u FLODEA_DATA "$PROJ/.build/debug/flodea" root --all | cut -f2)}") || { echo "先 swift build"; exit 1; }
[ -n "$DATA" ] || { echo "要用 DATA 指定一个临时数据目录"; exit 1; }
for real in $REALS; do
  [ "${DATA:A}" != "${real:A}" ] || { echo "DATA 是正式版或开发版正在用的数据目录（${real}），不能对着它跑"; exit 1; }
done

# 直接跑调试程序的话台前调度会把窗口收走，所以摆一个应用包壳；应用标识不能和预览用的偏好域同名
APP=/tmp/FlodeaPreview.app
pkill -x FlodeaPreview 2>/dev/null || true
bash -c "source '$HERE/bundle.sh' && assemble '$PROJ/.build/debug' '$APP' preview"
codesign --force --deep -s - "$APP" 2>/dev/null

if [ -n "$BACKDROP" ]; then swift "$HERE/backdrop.swift" 8 "$BACKDROP" & sleep 2.5; fi
args=(--env "FLODEA_DATA=$DATA")
for kv in "$@"; do args+=(--env "$kv"); done
FRONT=$(lsappinfo front)
open -g -n "$APP" "${args[@]}"                  # -g：不切到前台。预览窗口自己也不接键盘（KeyPanel.inert）
sleep "${WAIT:-2.5}"
PID=$(pgrep -x FlodeaPreview | head -1)
WID=$(swift - "$PID" <<'SWIFT'
import CoreGraphics
import Foundation
let pid = Int(CommandLine.arguments[1]) ?? 0
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w[kCGWindowOwnerPID as String] as? Int) == pid { print(w[kCGWindowNumber as String] as? Int ?? 0); break }
SWIFT
)
screencapture -x -o -l"$WID" "$OUT"
[ "$(lsappinfo front)" = "$FRONT" ] || echo "注意：预览期间前台应用变了（$FRONT → $(lsappinfo front)），检查是不是预览抢了前台"
if [ -n "$KEEP" ]; then echo "pid=$PID"; else kill "$PID"; fi
[ -z "$BACKDROP" ] || wait
