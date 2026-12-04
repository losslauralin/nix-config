#!/usr/bin/env bash
# 本脚本以只读方式列出相对上游有新版本的 flake input，不会修改 flake.lock。
#
# nix flake update 不支持 dry-run，nix flake metadata 也只报告当前锁定的 rev，不对比最新版本。
# 脚本将候选 lock 写入临时文件，再与 flake.lock 逐项对比 rev，从而不修改仓库文件。
#
# 脚本退出码恒为 0，离线、缺少 jq 或无法访问上游时均直接返回 0，不阻塞系统切换。
# 无法检查更新时必须在文件末尾输出警告，避免静默返回而被误认为全部已是最新。
set -euo pipefail

repo_root=$(jj root 2>/dev/null || git rev-parse --show-toplevel)
cd "$repo_root"

tmp=$(mktemp)
tmp_err=$(mktemp)
trap 'rm -f "$tmp" "$tmp_err" "${gh_netrc:-}"' EXIT

# 按行输出每个 input 的 `<名字> <rev>`，取自 root 的 inputs 映射，并跳过数组形式的 follows。
revs() {
	jq -r '. as $l | $l.nodes.root.inputs | to_entries[]
         | select(.value | type == "string")
         | "\(.key) \($l.nodes[.value].locked.rev // "-")"' "$1" | sort
}

# 未认证的 GitHub API 限额为每小时 60 次，一次全量解析需要 27 次请求。
# 触发限流时 Nix 会回退到缓存，导致 diff 为空并误报所有依赖已是最新。
# 这里通过 scripts/gh-auth-env.sh 从 gh 登录态获取凭据，将限额提升到每小时 5000 次。
# 该辅助脚本同时配置两种认证通道，因为 type="file" 的 input 只读取 netrc。
# gh_netrc 仅在辅助脚本成功创建临时 netrc 时才会被赋值，这里先初始化为空字符串以满足 set -u 下 EXIT trap 的引用要求。
gh_netrc=""
# source 路径在运行时拼接，shellcheck 无法静态追踪目标文件，因此禁用 SC1091。
# shellcheck disable=SC1091
. "$repo_root/scripts/gh-auth-env.sh"

# 保留 stderr 输出，因为无法访问上游时 Nix 仅在 stderr 记录错误并回退到缓存，退出码仍为 0。
# 回退后的候选 lock 与 flake.lock 相同，会造成 diff 为空，需要借助 stderr 区分查询失败与全部最新。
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
