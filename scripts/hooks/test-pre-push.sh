#!/bin/bash
# [INPUT]: 本检出（要有首次公开的提交 ANCHOR，最好也有旧开发历史 pre-public，没有就造一段假的）· scripts/hooks/pre-push
#          · 可选参数：禁词表文件（不给就用一个造出来的词，测试本身不含任何真禁词）
# [OUTPUT]: pre-push 的验红：在临时克隆里真的 git push 到本地裸仓（用 flodea.alsoPublic 把裸仓当公开仓），FAIL 数即退出码
# [POS]: scripts/hooks/ 的自测；改了 pre-push 就跑一遍。不碰任何真远端，不改本检出的配置
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
#
# 用法：scripts/hooks/test-pre-push.sh [禁词表文件]
set -u
HOOKS="$(cd "$(dirname "$0")" && pwd)"
SRC="$(git -C "$HOOKS" rev-parse --show-toplevel)"
ANCHOR=$(sed -n 's/^ANCHOR=\([0-9a-f]*\).*/\1/p' "$HOOKS/pre-push")
SB=$(mktemp -d); trap 'rm -rf "$SB"' EXIT
PASS=0; FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS+1)); }
bad() { echo "  ✗ $1"; FAIL=$((FAIL+1)); }

if [ -n "${1:-}" ]; then WORDS="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; WORD=$(grep -v '^[[:space:]]*$' "$WORDS" | head -1)
else WORDS="$SB/words"; WORD="selftest-forbidden-$RANDOM"; printf '%s\n\n' "$WORD" > "$WORDS"; fi

git clone -q --no-local "$SRC" "$SB/work" && cd "$SB/work" || exit 1
export GIT_CONFIG_GLOBAL="$SB/gitconfig"; git config --global init.defaultBranch main
git config user.name tester; git config user.email 1+tester@users.noreply.github.com
git checkout -q -B main "$ANCHOR"
if git rev-parse -q --verify origin/pre-public >/dev/null; then git branch -q -f pre-public origin/pre-public
else git checkout -q --orphan pre-public && git commit -q --allow-empty -m "old history" && git checkout -q main; fi
git config core.hooksPath "$HOOKS"; git config flodea.forbiddenWords "$WORDS"
fresh() { rm -rf "$SB/pub.git" "$SB/arc.git"; git init -q --bare "$SB/pub.git"; git init -q --bare "$SB/arc.git"
          git remote remove pub 2>/dev/null; git remote add pub "$SB/pub.git"; git remote remove arc 2>/dev/null; git remote add arc "$SB/arc.git"
          git config --unset-all flodea.alsoPublic 2>/dev/null; git config --add flodea.alsoPublic "$SB/pub.git"; }
refs() { git --git-dir="$SB/pub.git" for-each-ref --format='%(refname)' | tr '\n' ' '; }
# 拒绝要拒得对：第一个参数是 pre-push 报的原因里该有的字（防「脚本自己出错退出」冒充拒绝）
rejected() { local why="$1"; shift
    if git push -q "$@" >/dev/null 2>"$SB/err"; then bad "该拒没拒：git push $*（公开仓现在：$(refs)）"
    elif grep -q "拒绝推往公开仓.*$why" "$SB/err"; then ok "拒绝（${why}）：git push $*"
    else bad "拒了但原因不对：git push $* · $(grep -v '^ *$' "$SB/err" | head -2 | tr '\n' ' ')"; fi; }
accepted() { if git push -q "$@" >/dev/null 2>"$SB/err"; then ok "放行：git push $*"; else bad "该放没放：git push $* · $(head -2 "$SB/err" | tr '\n' ' ')"; fi; }

echo "① 旧开发历史推不进公开仓"
fresh
rejected "只推 main" pub pre-public
rejected "起点不是" pub pre-public:main
rejected "只推 main" pub --all
rejected "只推 main" pub --mirror
[ -z "$(refs)" ] && ok "公开仓还是空的" || bad "公开仓里进了东西：$(refs)"

echo "② main 上夹一个带禁词的提交"
fresh; git checkout -q -b dirty main; echo "note: $WORD" > leak.txt; git add leak.txt; git commit -qm "add note"
rejected "内容里有禁词" pub dirty:main
git checkout -q main; git commit -q --allow-empty -m "mentions $WORD in the message"; rejected "说明里有禁词" pub main; git reset -q --hard "$ANCHOR"

echo "③ 邮箱不是 noreply、删分支、别的分支名、标签"
fresh; git -c user.email=someone@example.com commit -q --allow-empty -m "wrong identity"; rejected "不是 noreply" pub main; git reset -q --hard "$ANCHOR"
accepted pub main; rejected "不许删" pub :main; rejected "只推 main" pub main:refs/heads/dev
git tag -a v0.0.0-old -m old pre-public; rejected "起点不是" pub v0.0.0-old
git tag -a v0.0.0-ok -m "first public" main; accepted pub v0.0.0-ok
git tag -a v0.0.1-bad -m "note $WORD" main; rejected "标签.*禁词" pub v0.0.1-bad
git tag -d v0.0.0-old v0.0.0-ok v0.0.1-bad >/dev/null

echo "④ 正常推 main 能过；推往存档仓不拦；读不到禁词表就拒"
fresh; git commit -q --allow-empty -m "a normal change"; accepted pub main
[ "$(git --git-dir="$SB/pub.git" rev-parse main)" = "$(git rev-parse main)" ] && ok "公开仓的 main 就是本地的 main" || bad "公开仓的 main 不对"
accepted arc pre-public; accepted arc --all
git config flodea.forbiddenWords "$SB/no-such-file"; git commit -q --allow-empty -m "another"; rejected "读不到禁词表" pub main; git config flodea.forbiddenWords "$WORDS"

echo
echo "通过 $PASS 项，没过 $FAIL 项"
exit "$FAIL"
