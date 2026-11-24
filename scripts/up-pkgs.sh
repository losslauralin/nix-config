#!/usr/bin/env bash
# 按包表把本地包推到上游最新 release —— 只用 GitHub release 的元数据, 不下载任何 asset。
#
# 为什么不用 nix-update 算 hash: 它对 hash 只有"下下来重算"一条路。`--version=skip` 只跳过
# 版本查询, 源码里 update_hash 仍为 True, 于是每个包每轮都把 release asset 整个拉一遍
# —— 版本根本没变的也照拉, 6 个包一轮约 595 MB, 一小时。
# GitHub 的 release asset 自带 `digest: sha256:<hex>`, 它就是 fetchurl 要的那个 hash 的十六
# 进制形式, 转成 SRI 逐字节相同 (已实测)。所以版本和 hash 都能由一次元数据查询写出来:
# 换掉的是"算 hash 的方式", 判据一个字没改。
#
# 用法:
#   up-pkgs.sh [--dry-run] [--names] <包名>...
#     --names     只打印表里能推的包, 一行一个 (justfile 用它当名单)
#     --dry-run   只说会改什么, 不落文件 (DRY_RUN=1 同效)
#
# 失败隔离: 某个包取不到 release / asset 名对不上 / 上游没给 digest, 只记一笔并继续下一个;
# 末尾汇总 `更新 N / 未变 M / 失败 K`, 有失败则退出码 1。
set -euo pipefail

# 包表, 一行一个包, 五个字段用 | 分隔:
#   包名 | GitHub 仓库 | asset 名正则 | 通道 | asset 名属性
# 通道: stable = 只看 /releases/latest; any = 连预发布一起看 (axonhub 只发 rc, eta 两个
#   rc)。同一个 repo 里可能还挂着别的产品的发布 —— eta 的 v* 没有
#   eta-desktop-linux-x64.tar.gz, 而 desktop-v* 没有 eta-host-linux-x64 —— 所以 any 通道不是
#   "取列表第一条", 而是跳过 asset 名一条都对不上的 release。
# asset 名属性: 有值的包, 选中的 asset 文件名也写进那个属性 —— piliplus 的 URL 带构建号
# (`+5655`), 从版本推不出来, 只能照抄上游文件名。正则都锚定结尾, 免得把 .sha256/.sig 挑进来。
pkg_table='
eta-host|0xfe-project/eta|^eta-host-linux-x64$|any|
eta-desktop|0xfe-project/eta|^eta-desktop-linux-x64[.]tar[.]gz$|any|
paseo-desktop|getpaseo/paseo|^Paseo-.*-amd64[.]deb$|stable|
axonhub-desktop|looplj/axonhub|^axonhub-desktop-.*-linux-amd64[.]tar[.]gz$|any|
mygo-music|egoist/mygo-music|^mygo-music-.*-linux-amd64[.]tar[.]gz$|stable|
pulse|egoist/pulse-feedback|^pulse-.*-linux-amd64[.]tar[.]gz$|stable|
piliplus|bggRGjQaUbCoE/PiliPlus|^PiliPlus_linux_.*_amd64[.]deb$|stable|assetName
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

row_for() { # <包名> -> 表里那一行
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

# 包文件里的三个字段: version 取顶层第一个; src 的 hash 必须从 `src = fetchurl` 之后找 ——
# eta 这种还有第二个 fetchurl (logo), 直接抓文件里第一个 hash 会抓错。
read_version() {
	sed -n 's/^[[:space:]]*version = "\(.*\)";$/\1/p' "$1" | head -n1
}

src_hash_line() { # 输出 "<行号><TAB><hash>"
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

read_attr() { # <文件> <属性名>
	local file=$1 attr=$2
	sed -n 's/^[[:space:]]*'"$attr"' = "\(.*\)";$/\1/p' "$file" | head -n1
}

set_attr_line() { # <文件> <行号> <新值>
	local esc=${3//&/\\&}
	sed -i "${2}s|= \"[^\"]*\";|= \"$esc\";|" "$1"
}

set_attr_value() { # <文件> <属性> <新值>: 改 version / assetName 这种单行属性
	local lineno
	lineno=$(grep -nE "^[[:space:]]*$2 = \"" "$1" | head -n1 | cut -d: -f1)
	[[ -n $lineno ]] || return 1
	set_attr_line "$1" "$lineno" "$3"
}

# sha256 十六进制 -> SRI。顺手证明 digest 就是 fetchurl 的那个 hash: 同一串字节换个编码。
# 不用 xxd (这台机器没装), 用 bash 自己的 \xNN 转义凑出字节再交给 base64。
sri_from_hex() {
	local hex=$1 esc='' i
	[[ $hex =~ ^[0-9a-f]{64}$ ]] || return 1
	for ((i = 0; i < 64; i += 2)); do esc+="\\x${hex:i:2}"; done
	printf 'sha256-%s' "$(printf '%b' "$esc" | base64 -w0)"
}

# 一次元数据查询: 只取每个 release 的 tag 和 asset 名与 digest, 不含下载地址。
#
# 两种通道都回一个列表: stable 是 /releases/latest 那一条, any 是连预发布的那批 (GitHub 的
# 顺序, 最新在前)。挑哪一条由调用方按 asset 正则决定 —— 见 update_one 里的候选挑选。
release_meta() { # <repo> <通道>
	local repo=$1 channel=$2
	if [[ $channel == any ]]; then
		gh api "repos/$repo/releases?per_page=20" \
			--jq '[.[] | select(.draft == false) | {tag: .tag_name, assets: [.assets[] | {name, digest}]}]'
	else
		gh api "repos/$repo/releases/latest" \
			--jq '[{tag: .tag_name, assets: [.assets[] | {name, digest}]}]'
	fi
}

updated=()
unchanged=()
failed=()
kind=
detail=

update_one() { # <包名>; 结论写进 kind / detail
	local name=$1 row repo asset_re channel asset_attr
	local file tag version meta asset digest sri backup
	local cur_ver hash_line cur_hash cur_asset new_hash_line
	kind=failed

	row=$(row_for "$name") || {
		# 拆过的包 (eta -> eta-host + eta-desktop) 还按老名字给时, 表里查不到 —— 把前缀
		# 对得上的名字报出来, 比一句"不在表里"有用。判据是"表里有以 <名字>- 开头的行",
		# 不写死任何包名。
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

	# 挑候选。stable 通道只问 /releases/latest, 那一条就是唯一候选, 它匹配不上照旧由下面的
	# asset 个数报错。any 通道里同一个 repo 可能还挂着别的产品的发布 (eta 的 desktop-v* 就没有
	# eta-host-linux-x64), 那些一条 asset 都对不上的直接跳过, 取第一条真能匹配的。顺序用 GitHub
	# 给的, 不按版本号自己排; 一条都匹配不上就报出扫了几条, 不静默退到列表第一条。
	local rel_idx=0 scanned=1 i rel_assets
	if [[ $channel == any ]]; then
		rel_idx=-1
		scanned=$(jq -r 'length' <<<"$meta")
		for ((i = 0; i < scanned; i++)); do
			# 先整份取出来再 grep: grep -q 会提前关管道, 配合 pipefail 能把"匹配上了"读成失败。
			rel_assets=$(jq -r ".[$i].assets[]?.name" <<<"$meta")
			if grep -qE "$asset_re" <<<"$rel_assets"; then
				rel_idx=$i
				break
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
	# tag 到版本号: 剥到最后一个 `v` 后面的数字段 —— host 是 `v0.5.0-rc.5`, 桌面是
	# `desktop-v0.1.0-rc.9` (发布种类的前缀在 tag 里, 见上游 docs/release.md)。
	# `${tag#v}` 对后者原样不动, `##*v` 又会把 `v1.0.0-dev` 的 v 当分隔符, 所以按
	# "v 后面跟数字" 找; 全不匹配 (上游改用别的 tag 形状) 时原样保留, 交给下面的比较去报。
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

	# asset 名只有表里点名了属性的包才比 (piliplus 的 URL 里带构建号); 其余包的名字是
	# 由版本推出来的, 比它等于把"版本没变"判成"变了"。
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

	# 先备份: 写坏了就整份恢复, 不留半成品给人提交。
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
printf '%s%d 更新 / %d 未变 / %d 失败\n' "$prefix" "${#updated[@]}" "${#unchanged[@]}" "${#failed[@]}"
((${#failed[@]} == 0)) || exit 1
