#!/usr/bin/env bash
# 本脚本为当前 Nix 调用提供 GitHub API 认证额度，凭据取自 gh 登录态，不写入仓库或任何配置文件。
#
# 在 `set -euo pipefail` 之后通过 `. scripts/gh-auth-env.sh` 或 source 绝对路径加载本脚本。
# 调用方需在自身的 EXIT trap 中删除 `${gh_netrc:-}`，本脚本不注册 trap 以免覆盖调用方原有的清理逻辑。
# 本脚本导出 NIX_CONFIG 和 GITHUB_TOKEN，并设置供调用方清理的 gh_netrc 变量。
#
# 本脚本同时配置两条认证通道，原因如下：
#   - github 和 gitlab 等 fetcher 读取 NIX_CONFIG 中的 access-tokens，`nix flake update` 解析每个 `github:` input 的 HEAD 时使用该配置。
#     未认证限额为每小时 60 次，本仓库 27 个 input 全量解析一次即接近上限，第二次会返回 403。
#   - `type = "file"` 的普通文件 fetcher 不读取 access-tokens，只读取 netrc。
#     例如 NixKits 固定的 llama.cpp tag ref 地址 api.github.com/repos/ggml-org/llama.cpp/git/refs/tags/v0.6.0 就属于此类 input。
#     缺少 netrc 时每次刷新都会返回 403 并回退到缓存，虽然有 narHash 校验不影响构建，但更新检查会将获取失败误判为没有新版。
#
# 当系统未安装 gh 或未登录时，本脚本直接返回 0，不掩盖后续的限流或离线错误。
if ! command -v gh >/dev/null 2>&1; then
	return 0
fi

token=$(gh auth token 2>/dev/null) || return 0
[[ -n $token ]] || return 0

# 创建权限为 600 的临时 netrc 文件，由调用方的 trap 负责删除。
# 用户名使用 GitHub 对 token 认证通用的 x-access-token，避免写死具体账号名。
gh_netrc=$(mktemp)
chmod 600 "$gh_netrc"
printf 'machine api.github.com login x-access-token password %s\nmachine github.com login x-access-token password %s\n' \
	"$token" "$token" >"$gh_netrc"

NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}"
NIX_CONFIG+="access-tokens = github.com=$token"$'\n'
NIX_CONFIG+="netrc-file = $gh_netrc"
export NIX_CONFIG

# nix-update 查询 release 时读取 GITHUB_TOKEN，其默认使用的 atom feed 不受此限流影响。
export GITHUB_TOKEN="$token"
