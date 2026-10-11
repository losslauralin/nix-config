#!/usr/bin/env bash
# flake inputs 的上游更新提醒: 列出哪些 input 相对上游有新版。只读, 从不碰 flake.lock。
#
# 为什么不能直接问 nix —— `nix flake update` 没有 dry-run, `nix flake metadata` 只报
# 已锁定的 rev、没有 latest 可比。唯一不写仓库的做法是把候选 lock 写到临时文件, 再和
# flake.lock 逐个 input 比 rev。
#
# 退出码恒为 0: 这是一条提醒, 离线、缺 jq、取不到都只当"查不了", 不拦切换。
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

# 每个 input 一行 "<名字> <rev>"; 取自 root 的 inputs 映射, 跳过 follows 那种数组值。
revs() {
  jq -r '. as $l | $l.nodes.root.inputs | to_entries[]
         | select(.value | type == "string")
         | "\(.key) \($l.nodes[.value].locked.rev // "-")"' "$1" | sort
}

nix flake update --output-lock-file "$tmp" >/dev/null 2>&1 || exit 0

outdated=$(diff <(revs flake.lock) <(revs "$tmp") | awk '/^> /{print "  " $2}' || true)
[[ -n $outdated ]] || exit 0

echo "以下 flake input 有新版 (just up <名字> 可升, 或 just up all):" >&2
printf '%s\n' "$outdated" >&2
