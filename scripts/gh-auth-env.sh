#!/usr/bin/env bash
# 给这一次的 nix 调用提权到 GitHub API 的认证额度; 凭据取自 gh 自己的登录态, 不落仓库、不落
# 任何配置文件。
#
# 用法: 在 `set -euo pipefail` 之后 `. scripts/gh-auth-env.sh` (或者 source 绝对路径), 然后把
# ${gh_netrc:-} 加进调用方自己的 EXIT trap 里删掉 —— 这里不设 trap, 免得把调用方原有的覆盖掉。
# 它导出三样: NIX_CONFIG、GITHUB_TOKEN、以及给调用方清理用的 $gh_netrc。
#
# 为什么两条通道都得上:
#   - github/gitlab 那类 fetcher 认 NIX_CONFIG 里的 access-tokens。`nix flake update` 解析每个
#     `github:` input 的 HEAD 就走这里; 未认证只有 60 次/小时, 而本仓库 27 个 input 全量解析
#     一趟就逼近上限, 跑第二遍全 403。
#   - 普通文件 fetcher (flake input 里 `type = "file"` 那种, 例如 NixKits 钉住的 llama.cpp
#     tag ref: api.github.com/repos/ggml-org/llama.cpp/git/refs/tags/v0.6.0) **不吃
#     access-tokens**, 只认 netrc。漏掉它那一条每次刷新都 403 然后回退缓存, 在日志里留一行
#     warning —— 内容有 narHash 钉着, 构建不受影响, 但"取不到"会一直被当成"没有新版"。
#
# gh 没装/没登录时什么都不做: 让限流或离线自己说话, 不假装成功。
if ! command -v gh >/dev/null 2>&1; then
  return 0
fi

token=$(gh auth token 2>/dev/null) || return 0
[[ -n $token ]] || return 0

# 600 的临时 netrc: 用完调用方的 trap 删。用户名用 x-access-token (GitHub 对 token 认证的
# 通用约定, 不写死某个账号名)。
gh_netrc=$(mktemp)
chmod 600 "$gh_netrc"
printf 'machine api.github.com login x-access-token password %s\nmachine github.com login x-access-token password %s\n' \
  "$token" "$token" >"$gh_netrc"

NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}"
NIX_CONFIG+="access-tokens = github.com=$token"$'\n'
NIX_CONFIG+="netrc-file = $gh_netrc"
export NIX_CONFIG

# nix-update 的 release 查询认这个变量 (它默认走 atom feed, 那条不限流)。
export GITHUB_TOKEN="$token"
