#!/usr/bin/env bash
# flake inputs 的上游更新提醒: 列出哪些 input 相对上游有新版。只读, 从不碰 flake.lock。
#
# 为什么不能直接问 nix —— `nix flake update` 没有 dry-run, `nix flake metadata` 只报
# 已锁定的 rev、没有 latest 可比。唯一不写仓库的做法是把候选 lock 写到临时文件, 再和
# flake.lock 逐个 input 比 rev。
#
# 退出码恒为 0: 这是一条提醒, 离线、缺 jq、取不到都只当"查不了", 不拦切换 —— 但"查不了"
# 必须说出来 (见文件末尾那段), 否则它和"全都最新"长得一模一样。
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

tmp=$(mktemp)
tmp_err=$(mktemp)
trap 'rm -f "$tmp" "$tmp_err" "${gh_netrc:-}"' EXIT

# 每个 input 一行 "<名字> <rev>"; 取自 root 的 inputs 映射, 跳过 follows 那种数组值。
revs() {
  jq -r '. as $l | $l.nodes.root.inputs | to_entries[]
         | select(.value | type == "string")
         | "\(.key) \($l.nodes[.value].locked.rev // "-")"' "$1" | sort
}

# 未认证的 GitHub API 只有 60 次/小时, 一次全量解析就要 27 问, 限流时 nix 会回退到缓存、diff
# 恒为空 —— 于是这条提醒在最需要它的时候谎报"全都最新"。这里从 gh 的登录态取凭据 (见那个
# helper: 两条通道, 因为 type="file" 的 input 只认 netrc), 提到 5000 次/小时。
# gh_netrc 由那个 helper 赋值 (它成功才建临时 netrc), 这里先占个名字: set -u 下的 trap 要求
# 它先有定义。
gh_netrc=""
# 路径是运行期拼的, 静态检查跟不进去 —— 显式关掉那一条, 不是没看。
# shellcheck disable=SC1091
. "$repo_root/scripts/gh-auth-env.sh"

# stderr 不再丢掉: 取不到上游时 nix 只在 stderr 上说一句就回退到缓存 (退出码仍是 0), 而
# 回退后的候选 lock 与 flake.lock 一样, diff 恒为空 —— 那是"查不了", 不是"全都最新"。
if ! nix flake update --output-lock-file "$tmp" >/dev/null 2>"$tmp_err"; then
  echo "warning: nix flake update 没跑成, 这次查不了 —— 不等于全都最新:" >&2
  tail -5 "$tmp_err" | sed -e '/./,$!d' -e 's/^/  /' >&2
  exit 0
fi

outdated=$(diff <(revs flake.lock) <(revs "$tmp") | awk '/^> /{print "  " $2}' || true)
failures=$(grep -o "unable to download '[^']*'" "$tmp_err" | sort -u || true)

if [[ -n $outdated ]]; then
  echo "以下 flake input 有新版 (just up <名字> 可升, 或 just up all):" >&2
  printf '%s\n' "$outdated" >&2
fi

if [[ -n $failures ]]; then
  echo "warning: 下列上游取不到 (限流/离线), 上面的结论不完整 —— 不等于全都最新:" >&2
  printf '%s\n' "$failures" | sed 's/^/  /' >&2
fi
