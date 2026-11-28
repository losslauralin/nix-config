#!/usr/bin/env bash
# 按包表把本地包更新到上游最新 release。脚本只查询 GitHub release 元数据，不下载 asset。
#
# 本脚本不用 nix-update 计算 hash。nix-update 只能下载 asset 后重算 hash。即使传入
# `--version=skip`，它也只跳过版本查询，源码里的 update_hash 仍为 True。因此每轮更新都会
# 重新下载全部 release asset，版本未变的包也会重新下载。6 个包每轮约需下载 595 MB，耗时
# 一小时。
# GitHub 的 release asset 在 digest 字段提供 `sha256:<hex>`。它就是 fetchurl 所需 hash 的
# 十六进制形式，已实测转为 SRI 后逐字节相同。单次元数据查询即可同时获得版本号和 hash。
# 脚本只替换计算 hash 的方式，不改变更新判据。
#
# 用法:
#   up-pkgs.sh [--dry-run] [--names] <包名>...
#     --names     只打印包表中可更新的包名，每行一个，供 justfile 读取名单。
#     --dry-run   只输出计划变更，不写入文件。设置 DRY_RUN=1 效果相同。
#
# 单个包失败不会中断后续更新。若某个包获取不到 release、无法匹配 asset 名称或上游未提供
# digest，脚本记录失败并继续处理下一个包。脚本末尾汇总更新、未变和失败的数量。只要存在失败，
# 脚本就返回退出码 1。
set -euo pipefail

# 包表每行定义一个包，五个字段以 | 分隔:
#   包名 | GitHub 仓库 | asset 名称正则 | 通道 | asset 名称属性
# 通道字段支持 stable 和 any。stable 通道只查询 /releases/latest。any 通道会包含预发布版本，
# 因为 axonhub 只发布 rc，eta 的两个包也发布 rc。同一个仓库可能包含其他产品的发布。例如 eta
# 的 v* 发布不含 eta-desktop-linux-x64.tar.gz，desktop-v* 发布不含 eta-host-linux-x64。因此
# any 通道会跳过不含匹配 asset 的 release，并在剩下的候选里取 published_at 最新的一条。
# 若包定义了 asset 名称属性，脚本会把选中的 asset 文件名写入该属性。例如 piliplus 的下载地址
# 包含构建号 `+5655`，无法从版本号推导，只能直接写入上游文件名。所有 asset 正则均锚定行尾，
# 避免匹配 .sha256 或 .sig 文件。
pkg_table='
eta-host|0xfe-project/eta|^eta-host-linux-x64$|any|
eta-desktop|0xfe-project/eta|^eta-desktop-linux-x64[.]tar[.]gz$|any|
axonhub-desktop|looplj/axonhub|^axonhub-desktop-.*-linux-amd64[.]tar[.]gz$|any|
mygo-music|egoist/mygo-music|^mygo-music-.*-linux-amd64[.]tar[.]gz$|stable|
pulse|egoist/pulse-feedback|^pulse-.*-linux-amd64[.]tar[.]gz$|stable|
piliplus|bggRGjQaUbCoE/PiliPlus|^PiliPlus_linux_.*_amd64[.]deb$|stable|assetName
cc-switch|farion1231/cc-switch|^CC-Switch-v.*-Linux-x86_64[.]deb$|stable|
rime-wanxiang|amzxyz/rime-wanxiang|^rime-wanxiang-moqi-fuzhu[.]zip$|stable|
'

dry_run=${DRY_RUN:-0}
names_only=0
want=()

while (($#)); do
	case $1 in
	--dry-run) dry_run=1 ;;
	--names) names_only=1 ;;
	-*) echo "不认识的选项: $1" >&2 && exit 2 ;;
	*) want+=("$1") ;;
	esac
	shift
done

row_for() { # 按包名返回包表中对应的行。
	local needle=$1 line
	for line in $pkg_table; do
		if [[ ${line%%|*} == "$needle" ]]; then
			printf '%s' "$line"
			return 0
		fi
	done
	return 1
}

table_names() {
	local line
	for line in $pkg_table; do printf '%s\n' "${line%%|*}"; done
}

if ((names_only)); then
	table_names
	exit 0
fi
((${#want[@]})) || {
	echo "用法: up-pkgs.sh [--dry-run] [--names] <包名>..." >&2
	exit 2
}

pkg_file() { printf 'pkgs/by-name/%s/package.nix' "$1"; }

# package.nix 中需要读写 version、src 的 hash 和可选的 asset 名称属性。version 取顶层第一处
# 定义。src 的 hash 必须从 `src = fetchurl` 之后开始查找。例如 eta 的 package.nix 包含用于
# logo 的第二个 fetchurl，直接查找全文件第一个 hash 会匹配错误。
read_version() {
	sed -n 's/^[[:space:]]*version = "\(.*\)";$/\1/p' "$1" | head -n1
}

src_hash_line() { # 输出 src 的 hash 行，格式为行号、制表符和 hash 值。
	awk '
		/src = fetchurl/ { in_src = 1 }
		in_src && !hit && /^[[:space:]]*hash = "/ {
			v = $0
			sub(/^[[:space:]]*hash = "/, "", v)
			sub(/".*$/, "", v)
			printf "%d\t%s\n", NR, v
			hit = 1
		}
	' "$1"
}

read_attr() { # 参数为文件路径和属性名，读取该属性的第一个值。
	local file=$1 attr=$2
	sed -n 's/^[[:space:]]*'"$attr"' = "\(.*\)";$/\1/p' "$file" | head -n1
}

set_attr_line() { # 参数为文件路径、行号和新值，替换该行等号后的字符串值。
	local esc=${3//&/\\&}
	sed -i "${2}s|= \"[^\"]*\";|= \"$esc\";|" "$1"
}

set_attr_value() { # 参数为文件路径、属性名和新值，修改 version 或 assetName 等单行属性。
	local lineno
	lineno=$(grep -nE "^[[:space:]]*$2 = \"" "$1" | head -n1 | cut -d: -f1)
	[[ -n $lineno ]] || return 1
	set_attr_line "$1" "$lineno" "$3"
}

# 将 sha256 十六进制字符串转为 SRI 格式。GitHub 的 digest 与 fetchurl 所需 hash 字节相同，
# 仅编码不同。本机未安装 xxd，脚本使用 bash 的 \xNN 转义还原原始字节，再通过 base64 编码。
sri_from_hex() {
	local hex=$1 esc='' i
	[[ $hex =~ ^[0-9a-f]{64}$ ]] || return 1
	for ((i = 0; i < 64; i += 2)); do esc+="\\x${hex:i:2}"; done
	printf 'sha256-%s' "$(printf '%b' "$esc" | base64 -w0)"
}

# 单次元数据查询只获取每个 release 的 tag、发布时间、asset 名称和 digest，不获取下载地址。
# 两种通道均返回列表。stable 通道只包含 /releases/latest 返回的那一条记录。any 通道返回包含
# 预发布在内的全部记录，用 --paginate 分页取全，不只取第一页。这个端点不保证按发布时间倒序
# 返回：实测 0xfe-project/eta 的第一条是 v0.5.0-rc.9，比它新的 v0.5.0-rc.11 和 v0.5.0-rc.12
# 排在后面。因此每条记录保留 published_at，由调用方 update_one 按时间挑最新的一条，不依赖
# 返回顺序。--slurp 不能与 --jq 同用，分页得到的多个数组由 jq -s 合并。
release_meta() { # 参数为仓库名和通道名，查询并返回 release 元数据列表。
	local repo=$1 channel=$2
	if [[ $channel == any ]]; then
		gh api --paginate "repos/$repo/releases?per_page=100" |
			jq -s '[.[][] | select(.draft == false and .published_at != null)
				| {tag: .tag_name, published: .published_at,
					assets: [.assets[] | {name, digest}]}]'
	else
		gh api "repos/$repo/releases/latest" \
			--jq '[{tag: .tag_name, published: .published_at, assets: [.assets[] | {name, digest}]}]'
	fi
}

updated=()
unchanged=()
failed=()
kind=
detail=

update_one() { # 更新单个包，将结果状态和说明写入全局变量 kind 和 detail。
	local name=$1 row repo asset_re channel asset_attr
	local file tag version meta asset digest sri backup
	local cur_ver hash_line cur_hash cur_asset new_hash_line
	kind=failed

	row=$(row_for "$name") || {
		# 已拆分的包如果仍按旧名称传入，包表中无法查到。例如 eta 已拆分为 eta-host 和
		# eta-desktop。脚本会查找包表中以传入名称加连字符开头的包名并提示，不硬编码具体包名。
		local near
		near=$(table_names | awk -v p="$name-" 'index($0, p) == 1' | paste -sd ' ' -)
		if [[ -n $near ]]; then
			detail="不在 scripts/up-pkgs.sh 的包表里; $name 已经拆成: $near"
		else
			detail="不在 scripts/up-pkgs.sh 的包表里"
		fi
		return 0
	}
	IFS='|' read -r _ repo asset_re channel asset_attr <<<"$row"
	file=$(pkg_file "$name")
	[[ -f $file ]] || {
		detail="没有 $file"
		return 0
	}

	if ! meta=$(release_meta "$repo" "$channel" 2>&1); then
		detail="取 $repo 的 release 元数据失败: $(head -n1 <<<"$meta")"
		return 0
	fi

	# 选择候选 release。stable 通道只查询 /releases/latest，返回的记录就是唯一候选。如果该
	# 记录无法匹配，后续 asset 数量校验会报错。any 通道中同一仓库可能包含其他产品的发布。
	# 例如 eta 的 desktop-v* 不含 eta-host-linux-x64。脚本先筛出所有带匹配 asset 的 release，
	# 再在候选里取 published_at 最大的一条，既不依赖 GitHub 的返回顺序，也不按版本号字符串
	# 排序（不同发布类型的 tag 前缀不同）。若全部未匹配，脚本报告已扫描的 release 数量，不回退
	# 到列表第一条。
	local rel_idx=0 scanned=1 i rel_assets pub newest_pub=
	if [[ $channel == any ]]; then
		rel_idx=-1
		scanned=$(jq -r 'length' <<<"$meta")
		for ((i = 0; i < scanned; i++)); do
			# 先将 asset 名称列表完整读入变量，再执行 grep。grep -q 匹配后会提前关闭管道，配合
			# pipefail 会使管道整体返回失败状态，导致匹配成功被误判为失败。
			rel_assets=$(jq -r ".[$i].assets[]?.name" <<<"$meta")
			grep -qE "$asset_re" <<<"$rel_assets" || continue
			# published_at 是 GitHub 统一给出的 UTC 时间戳，形如 2026-11-26T13:04:58Z。字段宽度
			# 固定，字符串比较即时间先后。
			pub=$(jq -r ".[$i].published // empty" <<<"$meta")
			if [[ -z $newest_pub || $pub > $newest_pub ]]; then
				newest_pub=$pub
				rel_idx=$i
			fi
		done
		if ((rel_idx < 0)); then
			detail="$repo 扫了 $scanned 个 release, 没有一个带 $asset_re 的 asset"
			return 0
		fi
	fi
	tag=$(jq -r ".[$rel_idx].tag // empty" <<<"$meta")
	[[ -n $tag ]] || {
		detail="$repo 没有可用的 release (通道 $channel)"
		return 0
	}
	# 从 tag 提取版本号时，脚本取最后一个 `v` 后紧跟数字的片段。例如 host 的 tag 为
	# `v0.5.0-rc.5`，桌面端的 tag 为 `desktop-v0.1.0-rc.9`。发布类型前缀位于 tag 中，详见上游
	# docs/release.md。`${tag#v}` 无法去除桌面端的前缀。`${tag##*v}` 又会把 `v1.0.0-dev` 末尾的
	# v 当作分隔符。因此脚本按 v 后紧跟数字的模式提取版本号。若上游改用其他 tag 格式导致无法
	# 匹配，脚本保留原始 tag，交由后续比较逻辑处理。
	version=$(sed -E 's/.*v([0-9].*)$/\1/' <<<"$tag")
	meta=$(jq -c ".[$rel_idx]" <<<"$meta")

	mapfile -t matched < <(jq -r '.assets[].name' <<<"$meta" | grep -E "$asset_re" || true)
	if ((${#matched[@]} != 1)); then
		detail="$repo $tag 里匹配 $asset_re 的 asset 有 ${#matched[@]} 个, 该是 1 个"
		return 0
	fi
	asset=${matched[0]}

	digest=$(jq -r --arg n "$asset" '.assets[] | select(.name == $n) | .digest // ""' <<<"$meta")
	if [[ $digest != sha256:* ]]; then
		detail="$asset 上游没给 sha256 digest, 那就只能下载重算, 本脚本不做"
		return 0
	fi
	if ! sri=$(sri_from_hex "${digest#sha256:}"); then
		detail="$asset 的 digest 不是合法 sha256: $digest"
		return 0
	fi

	cur_ver=$(read_version "$file")
	hash_line=$(src_hash_line "$file")
	cur_hash=${hash_line#*$'\t'}
	cur_asset=
	[[ -n $asset_attr ]] && cur_asset=$(read_attr "$file" "$asset_attr")

	# 只有包表中指定了 asset 名称属性的包才比较 asset 名称。例如 piliplus 的下载地址包含构建号。
	# 其余包的 asset 名称由版本号推导而来，比较该字段会把版本未变的包误判为已变更。
	local asset_same=1
	if [[ -n $asset_attr && $cur_asset != "$asset" ]]; then asset_same=0; fi
	if [[ $cur_ver == "$version" && $cur_hash == "$sri" && $asset_same == 1 ]]; then
		kind=unchanged
		detail=$version
		return 0
	fi

	if ((dry_run)); then
		kind=would
		detail="$cur_ver -> $version ($asset)"
		return 0
	fi

	# 修改前先备份原文件。若写入失败或语法校验不通过，脚本恢复原文件，避免留下不完整的修改。
	backup=$(mktemp)
	cp --preserve=mode -- "$file" "$backup"
	local rc=0
	set_attr_value "$file" version "$version" || rc=1
	if [[ -n $asset_attr ]]; then
		set_attr_value "$file" "$asset_attr" "$asset" || rc=1
	fi
	new_hash_line=$(src_hash_line "$file")
	set_attr_line "$file" "${new_hash_line%%$'\t'*}" "$sri" || rc=1
	if ((rc == 0)) && ! nix-instantiate --parse "$file" >/dev/null 2>&1; then
		rc=1
	fi
	if ((rc != 0)); then
		cp --preserve=mode -- "$backup" "$file"
		rm -f "$backup"
		detail="改 $file 失败, 已恢复原样"
		return 0
	fi
	rm -f "$backup"
	kind=updated
	detail="$cur_ver -> $version ($asset)"
}

for name in "${want[@]}"; do
	update_one "$name"
	case $kind in
	updated)
		updated+=("$name")
		printf '更新    %-18s %s\n' "$name" "$detail"
		;;
	would)
		updated+=("$name")
		printf '将更新  %-18s %s\n' "$name" "$detail"
		;;
	unchanged) unchanged+=("$name") ;;
	failed)
		failed+=("$name")
		printf '失败    %-18s %s\n' "$name" "$detail" >&2
		;;
	esac
done

prefix=
((dry_run == 1)) && prefix='dry-run: '
printf '%s本地包: %d 更新 / %d 未变 / %d 失败\n' "$prefix" "${#updated[@]}" "${#unchanged[@]}" "${#failed[@]}"
((${#failed[@]} == 0)) || exit 1
