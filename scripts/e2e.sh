#!/bin/bash
# [INPUT]: 已安装的开发版 ~/Applications/Flodea Dev.app（scripts/build.sh 装的）· scripts/e2e/*.swift（按文件名顺序拼成一份再跑；拆成几片只为每个文件不超过 800 行）· 本终端的辅助功能权限
# [OUTPUT]: 在一次性的临时数据目录上对开发版跑端到端实测（界面固定中文：FLODEA_LANG=zh-Hans）；结束后（无论成败）把开发版按它平常的样子重新打开。正式版 /Applications/Flodea.app 全程不碰
# [POS]: 发版前的真实回归入口。会把「文本编辑」和 Chrome 切到前台、在 Chrome 开一个测试标签并关掉，占用键盘鼠标十来分钟（每节前要等空闲 20 秒）。
#        安全门在 e2e/1-安全与按键.swift 里：开始前键盘鼠标空闲满 60 秒、每节前满 20 秒才发按键；运行中前台被切走或有人动键盘鼠标立即中止；
#        开发版的浮窗和输入条被别的程序的窗口盖着时用辅助功能挪开（只挪自己的窗口，不发按键）；
#        剪贴板开始前存档、结束（含中止）原样放回；文本编辑只关自己开的文稿，不退出它（别人开着的文稿不动）
#        E2E_ONLY=settings 只跑设置窗口那一节（6-设置.swift）：开发版带打开设置的口子启动、界面语言写在实测偏好域里（不用 FLODEA_LANG）、截图进 build/settings-layout/实测/；被打断不中止，等空闲重来
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$HOME/Applications/Flodea Dev.app"
[ -d "$APP" ] || { echo "没装开发版，先跑 scripts/build.sh"; exit 1; }

# 空闲门在 e2e/1-安全与按键.swift 里：发第一个按键前等键盘鼠标空闲满 60 秒（E2E_IDLE_START）、每节前满 20 秒（E2E_IDLE_SECTION），等不到就中止。
TMP="$(mktemp -d /tmp/flodea-e2e.XXXXXX)"
DATA="$TMP/data"
PREFS="com.axe.flodea.e2e"        # 实测用自己的偏好域：用户的筛选、钉住、上次用的事一概不动
restore() {                       # 一定把开发版切回它自己的数据目录（正式版从头到尾没被停过）
    pkill -x FlodeaDev 2>/dev/null; sleep 1
    open "$APP"                   # 文本编辑不退出：e2e 已只关自己开的文稿，退出会连别人开着的未存文稿一起处理掉
    echo "开发版已切回它自己的数据目录；本次测试数据留在 $TMP"
}
trap restore EXIT

mkdir -p "$DATA/未分组" "$DATA/读书笔记" "$DATA/周报"
note() { printf -- '---\ncreated: %s\ndone:\n---\n\n%s\n' "$2" "$3" > "$DATA/$1"; }
note "读书笔记/20261113-100000-000.md" "2026-11-13 10:00:00" "甲：读书会第一次加一个 #选题 投票"
note "读书笔记/20261113-090000-000.md" "2026-11-13 09:00:00" "乙：How should configuration migrations work?"
printf -- '---\ncreated: 2026-11-13 08:00:00\ndone:\napp: Claude\ntitle: Compare configuration formats\n---\n\n> Use **TOML as the default** format.\n\n丙：可以当论据\n' > "$DATA/周报/20261113-080000-000.md"
printf '%s' '{\rtf1\ansi\deff0{\fonttbl{\f0 Helvetica;}}\f0\fs36 Flodea capture test: use {\b TOML as the default} format, {\i backed} by a schema.\par}' > "$TMP/e2e-sample.rtf"

printf '%s' '<!doctype html><meta charset="utf-8"><title>Flodea E2E Sample</title><p>Chrome sample: <strong>bold claim</strong> and <em>nuance</em> with <code>code</code>.</p><ul><li>one</li><li>two</li></ul>' > "$TMP/e2e-sample.html"

pkill -x FlodeaDev 2>/dev/null; sleep 1
defaults delete "$PREFS" 2>/dev/null
if [ "${E2E_ONLY:-}" = "settings" ]; then
    # 设置那一节要真切换界面语言：不用 FLODEA_LANG（它压过用户的选择），把中文写进实测自己的偏好域；
    # 带 FLODEA_DEV_OPEN_SETTINGS=1 启动就打开设置窗口（只有 build.sh 装的开发版认，正式版的程序里没有）；截图放 build/settings-layout/实测/
    defaults write "$PREFS" language zh-Hans
    export E2E_SHOTS="${E2E_SHOTS:-$ROOT/build/settings-layout/实测}"
    open --env FLODEA_DATA="$DATA" --env FLODEA_DEFAULTS="$PREFS" --env FLODEA_DEV_OPEN_SETTINGS=1 "$APP"; sleep 2
else
    # 固定中文界面：e2e 按中文的无障碍标签找按钮、核对中文目录名（未分组 · _附件），不随这台机器的系统语言变
    open --env FLODEA_DATA="$DATA" --env FLODEA_DEFAULTS="$PREFS" --env FLODEA_LANG=zh-Hans "$APP"; sleep 2
fi
cat "$ROOT"/scripts/e2e/*.swift > "$TMP/e2e.swift"     # 几片拼成一份：和原来那一个文件一样，在同一个顶层里按顺序跑
swift "$TMP/e2e.swift" "$DATA" "$TMP/e2e-sample.rtf" "$TMP/e2e-sample.html"
