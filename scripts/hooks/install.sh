#!/bin/bash
# [INPUT]: 一个禁词表文件的路径（放在仓库外面，一行一个词）· 这个检出现在的钩子配置（core.hooksPath · .git/hooks 里不是样例的文件）
# [OUTPUT]: 本检出的 git config：core.hooksPath = scripts/hooks（让 pre-push 生效）· flodea.forbiddenWords = 禁词表的绝对路径；再核对一遍装上了
# [POS]: 维护者在本机装推送闸门的唯一入口；重新克隆或换目录后跑一次。只改这个检出的本地配置，不碰全局配置、不碰别的仓
#        已经有别的钩子在用（core.hooksPath 指着别处，或 .git/hooks 里有真钩子）就停下，不替人挤掉：先把它们挪进 scripts/hooks/ 再装
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
#
# 用法：scripts/hooks/install.sh <禁词表文件>
#   贡献者不需要装：钩子只在推往 github.com/WangAxerold/Flodea 时才把关，推到自己的 fork 不受影响
set -euo pipefail
ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
WORDS="${1:-}"
[ -n "$WORDS" ] && [ -s "$WORDS" ] || { echo "用法：scripts/hooks/install.sh <禁词表文件>（文件要存在且不空）"; exit 1; }
WORDS="$(cd "$(dirname "$WORDS")" && pwd)/$(basename "$WORDS")"
case "$WORDS" in "$ROOT"/*) echo "禁词表不能放在仓库里面（词本身不能公开）：$WORDS"; exit 1 ;; esac

current="$(git -C "$ROOT" config --local --get core.hooksPath || true)"
if [ -n "$current" ] && [ "$current" != "scripts/hooks" ]; then
    echo "这个检出的 core.hooksPath 已经指着 ${current}，不替它换。先把那里的钩子挪进 scripts/hooks/ 再装"; exit 1
fi
global="$(git config --global --get core.hooksPath || true)"
[ -z "$global" ] || echo "注意：全局 core.hooksPath = ${global}，本检出的设置会盖过它；那里的钩子在这个仓里不再生效"
real=$(find "$(git -C "$ROOT" rev-parse --git-path hooks)" -type f ! -name '*.sample' 2>/dev/null || true)
[ -z "$real" ] || { echo ".git/hooks 里有在用的钩子，装上后它们不再生效，先挪进 scripts/hooks/：$real"; exit 1; }

git -C "$ROOT" config --local core.hooksPath scripts/hooks
git -C "$ROOT" config --local flodea.forbiddenWords "$WORDS"
[ -x "$ROOT/scripts/hooks/pre-push" ] || { echo "scripts/hooks/pre-push 不可执行"; exit 1; }
echo "已装：core.hooksPath = $(git -C "$ROOT" config --get core.hooksPath) · 禁词表 = $(git -C "$ROOT" config --get flodea.forbiddenWords)（$(grep -cv '^[[:space:]]*$' "$WORDS") 个词）"
