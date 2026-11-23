#!/usr/bin/env bash
# rime-wanxiang 的 pin 维护: 检查 / 重钉 hash / 整个升版本。
#
# 两个源, 性质不一样:
#
#   1. rime-wanxiang-moqi-fuzhu.zip —— 上游 amzxyz/rime-wanxiang 的版本化 release,
#      URL 里带 version, 有版本号可钉。
#   2. wanxiang-lts-zh-hans.gram —— 400 MB 大模型语法包, 来自 OrdChaos/RIME-LMDG.snapshot
#      的快照 release。为什么不直连上游: 上游把它挂在滚动 tag `LTS` 下原地重传, 没有
#      版本号也没有历史, 内容一变仓库里的 hash 就烂一次, 而 nix 要等构建时把 400 MB
#      下完才报 mismatch; 2026-11-18 上游更直接把这个 asset 从 LTS 里删了(仓库同时改名
#      amzxyz/rime-wanxiang-data), 老 URL 现在 404。快照镜像把每次上游内容固化成不可变
#      release, tag 是上游 asset 的更新时刻 (GMT+8, YYYYmmddHHMMSS), 每个 tag 的内容
#      永不再变, 于是 URL 和 hash 可以一起钉死。
#
# 两个源的 hash 都取自 gh 的 asset digest, 不下载那 400 MB —— nix 要下完才报 mismatch,
# 这里不必陪着跑一遍。
#
# hash 为空是"还没填", 不是"过期": 把 hash 清成 "" 再让脚本填回, 是 fetchurl 包的标准重抓
# 步骤, 所以 --check 遇到空 hash 只提示一句、退出 0; --write / --update 负责填回去。
#
#   ./scripts/rime-wanxiang-pins.sh          # 检查: hash 是否还对得上, 过期非 0 退出
#   ./scripts/rime-wanxiang-pins.sh --write  # 只重钉过期 hash
#   ./scripts/rime-wanxiang-pins.sh --update # 升到上游 latest + 最新快照, 一次改完
#
# 需要已登录的 gh(顺便避开 GitHub 匿名限流)。要钉别的快照就手改 package.nix 里的
# gramSnapshot —— --update 只认最新那个。
#
# 退出码: 0 = pin 有效 (含 hash 空着待重打); 1 = pin 确定过期 (hash 变了 / 快照 release
# 不见了); 2 = 检查做不了(离线 / gh 没登录 / API 失败)。分开是为了让调用方区分"必须修"
# 和"这次查不了"。
set -euo pipefail

mode="check"
case "${1:-}" in
"" | --check) mode="check" ;;
--write) mode="repin" ;;
--update) mode="update" ;;
-h | --help)
	sed -n "2,31p" "$0"
	exit 0
	;;
*)
	printf "error: 未知参数 %s (可用: --check / --write / --update)\n" "$1" >&2
	exit 1
	;;
esac

say() { printf "%s\n" "$*"; }
die() {
	printf "error: %s\n" "$*" >&2
	exit 2
}
stale_error() {
	printf "error: %s\n" "$*" >&2
	exit 1
}

command -v gh >/dev/null || die "需要 gh (未安装或不在 PATH)"
gh auth status >/dev/null 2>&1 || die "gh 未登录: 跑 gh auth login"

repo_root=$(git rev-parse --show-toplevel)
pkg_file="$repo_root/pkgs/by-name/rime-wanxiang/package.nix"
gram_repo=OrdChaos/RIME-LMDG.snapshot
gram_asset=wanxiang-lts-zh-hans.gram

pinned_version=$(sed -n "s/^[[:space:]]*version = \"\(.*\)\";$/\1/p" "$pkg_file" | head -1)
[[ -n $pinned_version ]] || die "从 $pkg_file 读不到 version"
pinned_snapshot=$(sed -n "s/^[[:space:]]*gramSnapshot = \"\(.*\)\";$/\1/p" "$pkg_file" | head -1)
[[ -n $pinned_snapshot ]] || die "从 $pkg_file 读不到 gramSnapshot"

# asset 的 sha256 digest(hex) -> nix 认的 SRI
asset_sri() {
	local repo=$1 tag=$2 name=$3 digest
	digest=$(gh api "repos/$repo/releases/tags/$tag" \
		--jq ".assets[] | select(.name == \"$name\") | .digest // empty") ||
		die "gh api 取 $repo releases/tags/$tag 失败"
	[[ -n $digest ]] || die "$repo $tag 下没有 $name, 或 GitHub 没给该 asset 算 digest"
	nix hash convert --hash-algo sha256 --to sri "${digest#sha256:}"
}

latest_version=$(gh api repos/amzxyz/rime-wanxiang/releases/latest --jq .tag_name) ||
	die "gh api 取 rime-wanxiang releases/latest 失败"
latest_version=${latest_version#v}
[[ $latest_version =~ ^[0-9]+(\.[0-9]+)*$ ]] ||
	die "上游 latest tag 不是版本号: $latest_version (有没有被滚动 tag 顶掉?)"

# 最新快照: tag 是定宽时间戳, 字典序即时间序, 不依赖那个 "Latest" 标记标得对不对
latest_snapshot=$(gh api "repos/$gram_repo/releases?per_page=100" \
	--jq "[.[].tag_name | select(test(\"^[0-9]{14}$\"))] | sort | last") ||
	die "gh api 取 $gram_repo releases 失败"
[[ $latest_snapshot =~ ^[0-9]{14}$ ]] ||
	die "$gram_repo 里没有形如 YYYYmmddHHMMSS 的快照 tag"

target_version=$pinned_version
target_snapshot=$pinned_snapshot
if [[ $mode == update ]]; then
	target_version=$latest_version
	target_snapshot=$latest_snapshot
fi

# 钉住的快照还在吗 —— 快照不可变, 正常不会消失; 真没了就是 pin 已经拿不到文件,
# 这种情况重钉 hash 也救不了, 只能换 tag。
if ! err=$(gh api "repos/$gram_repo/releases/tags/$target_snapshot" 2>&1 >/dev/null); then
	[[ $err == *"HTTP 404"* ]] || die "gh api 取 $gram_repo releases/tags/$target_snapshot 失败: $err"
	stale_error "$gram_repo 里没有快照 $target_snapshot: 这个 pin 已经拿不到文件 (最新 $latest_snapshot)。跑 $0 --update, 或手改 package.nix 的 gramSnapshot"
fi

# package.nix 里两个 hash 按出现顺序 = zip, gram。算上空的那个: 空 hash 是待重打,
# 不是缺了东西, 数成 1 个只会把标准重抓步骤挡在门外。
mapfile -t pinned < <(grep -oE 'hash = "[^"]*"' "$pkg_file" | sed -E "s/^hash = \"(.*)\"$/\1/")
[[ ${#pinned[@]} -eq 2 ]] || die "$pkg_file 里预期两个 hash = \"...\" (可为空), 实际 ${#pinned[@]} 个"
for i in 0 1; do
	[[ -z ${pinned[$i]} || ${pinned[$i]} == sha256-* ]] ||
		die "$pkg_file 第 $((i + 1)) 个 hash 不是 sha256 SRI: ${pinned[$i]}"
done

# 写进数组的命令替换不触发 set -e: gh 一次抖动就会留下空元素, 那样 --write 会把 hash
# 写成 "". 逐个取并在这里明确退出 2 (查不了 ≠ pin 过期)。
want=()
add_want() {
	local sri
	sri=$(asset_sri "$1" "$2" "$3") || exit 2
	want+=("$sri")
}
add_want amzxyz/rime-wanxiang "v$target_version" rime-wanxiang-moqi-fuzhu.zip
add_want "$gram_repo" "$target_snapshot" "$gram_asset"
label=(
	"rime-wanxiang-moqi-fuzhu.zip (v$target_version)"
	"$gram_asset (快照 $target_snapshot)"
)

stale=0 # hash 与上游对不上: 确定过期, --check 非 0 退出
repin=0 # 有 hash 还空着: 待重打, --check 只提示, 不拦人
for i in 0 1; do
	if [[ -z ${pinned[$i]} ]]; then
		repin=1
		say "待重打 ${label[$i]}"
		say "      仓库 hash 还是空的, 跑 $0 --write 填回 (现在构建会停在 fake hash)"
	elif [[ ${pinned[$i]} == "${want[$i]}" ]]; then
		say "ok    ${label[$i]}"
	else
		stale=1
		say "过期  ${label[$i]}"
		say "      仓库 ${pinned[$i]}"
		say "      上游 ${want[$i]}"
	fi
done

# 版本 / 快照落后不算 pin 烂了: 换 tag 要人定。--check/--write 只提示, --update 才动手。
bump=0
if [[ $latest_version != "$pinned_version" ]]; then
	if [[ $mode == update ]]; then
		bump=1
		say "过期  version: 仓库 $pinned_version, 上游 latest $latest_version"
	else
		say "提示  上游 latest v$latest_version, 本仓钉 v$pinned_version (升级: $0 --update)"
	fi
fi
if [[ $latest_snapshot != "$pinned_snapshot" ]]; then
	if [[ $mode == update ]]; then
		bump=1
		say "过期  快照: 仓库 $pinned_snapshot, 最新 $latest_snapshot"
	else
		say "提示  有更新的快照 $latest_snapshot, 本仓钉 $pinned_snapshot (升级: $0 --update)"
	fi
fi

if ((stale || bump || repin)); then
	if [[ $mode == check ]]; then
		((stale)) || exit 0 # 只有空 hash: 命中待重打, 上面已经说过了
		stale_error "pin 过期 (nix 要等构建时把 400 MB 下完才发现): 跑 $0 --write 重钉 hash, 或 $0 --update 连版本/快照一起升"
	fi

	if [[ $target_version != "$pinned_version" ]]; then
		sed -i -E "s/^([[:space:]]*)version = \"$pinned_version\";$/\1version = \"$target_version\";/" "$pkg_file"
		say "已改 version: $pinned_version -> $target_version"
	fi
	if [[ $target_snapshot != "$pinned_snapshot" ]]; then
		sed -i -E "s/^([[:space:]]*)gramSnapshot = \"$pinned_snapshot\";$/\1gramSnapshot = \"$target_snapshot\";/" "$pkg_file"
		say "已改 gramSnapshot: $pinned_snapshot -> $target_snapshot"
	fi

	for i in 0 1; do
		awk -v n="$((i + 1))" -v new="${want[$i]}" '
      $0 ~ /hash = "[^"]*"/ {
        c++
        if (c == n) sub(/hash = "[^"]*"/, "hash = \"" new "\"")
      }
      { print }
    ' "$pkg_file" >"$pkg_file.tmp"
		mv "$pkg_file.tmp" "$pkg_file"
	done
	say "已重钉 hash: $pkg_file"

	if [[ $target_version != "$pinned_version" ]]; then
		say ""
		say "接下来自己核一遍: 上游改了 switches / schema 的话,"
		say "modules/desktop/input/fcitx5-rime-wanxiang.nix 里按下标写的 switches/@N/reset 会移位。"
	fi
else
	say "无需改动"
fi
