#!/usr/bin/env bash
# paseo 两侧版本的对齐: 检查 / 把 input 的 tag 挪到 nixpkgs 那一版。
#
# 为什么需要它 —— 桌面包借的是 nixpkgs 的 npmDeps:
#   modules/ai/paseo.nix: (inputs.paseo...desktop).override { inherit (pkgs) paseo; }
# 而上游 desktop-package.nix 把 "Same lockfile, same content" 写成前提, 所以 input
# 那棵树必须与 pkgs.paseo 同版。两侧的驱动方式却不对称:
#   - pkgs.paseo 跟着 nixpkgs 走: `just up all` / `just up nixpkgs` 一动它就变;
#   - input 钉的是 release tag, 而 nix flake update 对 tag 引用是 no-op —— 只能手改
#     flake.nix。
# 于是 nixpkgs 前进一次就可能把两侧拉错位, 症状却要等构建时才发现: 先下完 2.5 GiB
# 的 npm FOD, 再到 npm ci 那步对不上失败。flake.nix 里 paseo 那段注释写了这条规则,
# 但注释拦不住人 —— 这个脚本是执行者。
#
# nixpkgs 的版本与上游 tag 天生锁死 (它取源就是 tag = "v${version}"), 所以一旦不一致,
# 修法永远存在且机械: 把 tag 挪到 nixpkgs 那一版。
#
#   ./scripts/paseo-pins.sh          # 检查: 两侧是否同版, 不一致非 0 退出
#   ./scripts/paseo-pins.sh --align  # 不一致就改 flake.nix 的 tag 并重锁 paseo。
#                                    # 动了 flake.nix 就把它往 stdout 打一行 (给
#                                    # Justfile 决定提交哪些文件); 人看的走 stderr。
#
# --align 只在 flake.nix 干净时动手 —— 改完它要跟 flake.lock 一起提交, 脏着来会把在途
# 改动卷进那个提交。这一条顺带挡住了"手动钉超前": 那样 flake.nix 必然有未提交改动,
# 于是脚本只拒绝、不擅自往回改。(超前钉本来也不成立: desktop 的 npmDeps 只能来自
# nixpkgs 里有的那一版。)
#
# 退出码: 0 = 两侧同版 (或 --align 已对齐); 1 = 错位 (仅检查模式); 2 = 查不了或改不了
# (离线 / eval 失败 / flake.nix 有未提交改动 / 新 tag 解析不了)。
set -euo pipefail

mode="check"
case "${1:-}" in
"" | --check) mode="check" ;;
--align) mode="align" ;;
-h | --help)
  sed -n '2,26p' "$0"
  exit 0
  ;;
*)
  printf 'error: 未知参数 %s (可用: --check / --align)\n' "$1" >&2
  exit 1
  ;;
esac

# stdout 留给 --align 给的信号, 人读的一律 stderr。
say() { printf '%s\n' "$*" >&2; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 2
}

cd "$(git rev-parse --show-toplevel)"

flake_file=flake.nix
url_prefix='github:getpaseo/paseo/v'

# 两侧版本一次问出来。getFlake 读的是**工作区**(脏树照读), 所以不必先提交; 解析用的
# 是 flake.lock 里已锁定的 rev, 不需要 gh/token。
#
# 单引号是故意的: 下面 expr 里的 ${...} 是 Nix 的字符串插值, 正该原样交给 nix, 不该由
# shell 展开 —— 所以这条 SC2016 关掉, 而不是改用双引号。
# shellcheck disable=SC2016
pair=$(nix eval --impure --raw --expr '
  let
    f = builtins.getFlake (toString ./.);
    sys = builtins.currentSystem;
  in "${f.inputs.paseo.packages.${sys}.desktop.version} ${f.inputs.nixpkgs.legacyPackages.${sys}.paseo.version}"
') || die "问不到两侧版本: eval 失败 (离线? nixpkgs 里 paseo 没了? input 里 desktop 改名了?)"

read -r input_version nixpkgs_version <<<"$pair"
[[ -n $input_version && -n $nixpkgs_version ]] || die "eval 输出看不懂: '$pair'"

if [[ $input_version == "$nixpkgs_version" ]]; then
  say "ok    paseo 两侧同版: input tag v$input_version = pkgs.paseo $nixpkgs_version"
  exit 0
fi

say "错位  input 是 v$input_version, nixpkgs 的 pkgs.paseo 是 $nixpkgs_version"
if [[ $mode == check ]]; then
  say "      desktop 借 pkgs.paseo 的 npmDeps, 错版会让 npm ci 对不上 —— 而构建要先"
  say "      下完 2.5 GiB 的 npm FOD 才走到那一步。"
  say ""
  say "      修法: $0 --align  (把 $flake_file 的 tag 改成 v$nixpkgs_version 并重锁)"
  exit 1
fi

# ── --align ───────────────────────────────────────────────────────────────
[[ $nixpkgs_version =~ ^[0-9]+(\.[0-9]+)*$ ]] ||
  die "nixpkgs 里的 paseo 版本不是版本号: '$nixpkgs_version' (上游换成滚动版本了?), 不敢照它改 tag"

matches=$(grep -c "$url_prefix" "$flake_file" || true)
[[ $matches == 1 ]] || die "$flake_file 里 '$url_prefix' 出现 $matches 次, 预期 1 次, 不敢自动改"
git diff --quiet -- "$flake_file" ||
  die "$flake_file 有未提交改动 —— 对齐要连它一起提交, 会和你的改动混在一起。先收掉 (提交或 stash) 再跑。"

old_tag=$(sed -n "s|.*${url_prefix}\([^\"]*\)\".*|\1|p" "$flake_file" | head -1)
sed -i "s|${url_prefix}[^\"]*|${url_prefix}${nixpkgs_version}|" "$flake_file"

if ! out=$(nix flake update paseo 2>&1); then
  # 半成品不能留: 先把 tag 还原回去再报错。
  sed -i "s|${url_prefix}[^\"]*|${url_prefix}${old_tag}|" "$flake_file"
  printf '%s\n' "$out" >&2
  die "改完 tag 后 nix flake update paseo 失败, $flake_file 已还原。若是 GitHub API 限流 (403), 带上 gh 的 token 重试: NIX_CONFIG=\"access-tokens = github.com=\$(gh auth token)\""
fi

say "已对齐: $flake_file 的 paseo tag v$old_tag -> v$nixpkgs_version, flake.lock 里 paseo 已重锁"
printf '%s\n' "$flake_file"
