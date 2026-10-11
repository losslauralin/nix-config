#!/usr/bin/env bash
# rime-wanxiang 的 pin 维护: 检查 / 重钉 hash / 整个升版本。
#
# 为什么需要它 —— 第二个源是 RIME-LMDG `LTS` tag 下**原地重传**的滚动 asset:
# 没有版本号可钉, 上游改一次内容仓库里的 hash 就烂一次。而 nix 只在构建时才发现,
# 发现的方式是先把 398 MB 下完再报 hash mismatch, 于是每次升级都白卡一场、还得
# 手动去找新 hash。GitHub 的 asset API 直接给出 sha256 digest, 所以这三件事都
# 不需要下载任何东西:
#
#   ./scripts/rime-wanxiang-pins.sh          # 检查: hash/版本是否还对得上, 过期非 0 退出
#   ./scripts/rime-wanxiang-pins.sh --write  # 只重钉过期 hash
#   ./scripts/rime-wanxiang-pins.sh --update # 升到上游 latest: version + 两个 hash 一次改完
#
# 需要已登录的 gh(顺便避开 GitHub 匿名限流)。
#
# 退出码: 0 = pin 有效; 1 = pin 确定过期; 2 = 检查做不了(离线 / gh 没登录 / API 失败)。
# 分开是为了让 os-switch 能只对 1 拦人 —— 离线时 nh 照样能跑, 不该被挡。
set -euo pipefail

mode="check"
case "${1:-}" in
"" | --check) mode="check" ;;
--write) mode="repin" ;;
--update) mode="update" ;;
-h | --help)
  sed -n '2,20p' "$0"
  exit 0
  ;;
*)
  printf 'error: 未知参数 %s (可用: --check / --write / --update)\n' "$1" >&2
  exit 1
  ;;
esac

say() { printf '%s\n' "$*"; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 2
}
stale_error() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

command -v gh >/dev/null || die "需要 gh (未安装或不在 PATH)"
gh auth status >/dev/null 2>&1 || die "gh 未登录: 跑 gh auth login"

repo_root=$(git rev-parse --show-toplevel)
pkg_file="$repo_root/pkgs/by-name/rime-wanxiang/package.nix"

pinned_version=$(sed -n 's/^  version = "\(.*\)";$/\1/p' "$pkg_file" | head -1)
[[ -n $pinned_version ]] || die "从 $pkg_file 读不到 version"

# 上游 asset 的 sha256 digest(hex) -> nix 认的 SRI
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
  die "上游 latest tag 不是版本号: '$latest_version' (有没有被滚动 tag 顶掉?)"

target_version=$pinned_version
if [[ $mode == update ]]; then
  target_version=$latest_version
fi
# package.nix 里两个 hash 按出现顺序 = zip, gram
mapfile -t pinned < <(grep -oE 'hash = "sha256-[^"]+"' "$pkg_file" | sed -E 's/^hash = "(.*)"$/\1/')
[[ ${#pinned[@]} -eq 2 ]] || die "$pkg_file 里预期两个 sha256 hash, 实际 ${#pinned[@]} 个"

want=(
  "$(asset_sri amzxyz/rime-wanxiang "v$target_version" rime-wanxiang-moqi-fuzhu.zip)"
  "$(asset_sri amzxyz/RIME-LMDG LTS wanxiang-lts-zh-hans.gram)"
)
label=(
  "rime-wanxiang-moqi-fuzhu.zip (v$target_version)"
  "wanxiang-lts-zh-hans.gram (滚动 tag LTS)"
)

stale=0
for i in 0 1; do
  if [[ ${pinned[$i]} == "${want[$i]}" ]]; then
    say "ok    ${label[$i]}"
  else
    stale=1
    say "过期  ${label[$i]}"
    say "      仓库 ${pinned[$i]}"
    say "      上游 ${want[$i]}"
  fi
done

# 版本落后不算 pin 烂了: 升版本要人定。--check/--write 只提示, --update 才动手。
bump=0
if [[ $mode == update && $latest_version != "$pinned_version" ]]; then
  bump=1
  say "过期  version: 仓库 $pinned_version, 上游 latest $latest_version"
elif [[ $latest_version != "$pinned_version" ]]; then
  say "提示  上游 latest v$latest_version, 本仓钉 v$pinned_version (升级: $0 --update)"
fi

if ((stale || bump)); then
  if [[ $mode == check ]]; then
    stale_error "pin 过期 (nix 要到构建时才会发现, 且得先把 398 MB 下完): 跑 $0 --write 重钉 hash, 或 $0 --update 连版本一起升"
  fi

  if ((bump)); then
    sed -i "s/^  version = \"$pinned_version\";$/  version = \"$target_version\";/" "$pkg_file"
    say "已改 version: $pinned_version -> $target_version"
  fi

  for i in 0 1; do
    awk -v n="$((i + 1))" -v new="${want[$i]}" '
      $0 ~ /hash = "sha256-/ {
        c++
        if (c == n) sub(/sha256-[^"]+/, new)
      }
      { print }
    ' "$pkg_file" >"$pkg_file.tmp"
    mv "$pkg_file.tmp" "$pkg_file"
  done
  say "已重钉 hash: $pkg_file"

  if ((bump)); then
    say ""
    say "接下来自己核一遍: 上游改了 switches / schema 的话,"
    say "modules/desktop/input/fcitx5-rime-wanxiang.nix 里按下标写的 switches/@N/reset 会移位。"
  fi
else
  say "无需改动"
fi
