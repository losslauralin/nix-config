#!/usr/bin/env bash

# 为非 WSL 环境中的物理机和虚拟机配置 nix-daemon 代理。
#
# 用法：
#   ./nixdaemon-proxy.sh http    设置 HTTP 代理
#   ./nixdaemon-proxy.sh socks   设置 SOCKS5 代理
#   ./nixdaemon-proxy.sh off     清除代理设置

HTTP_PROXY_URL="http://127.0.0.1:7890"

# 使用 socks5h:// 让代理端解析 DNS。
SOCKS_PROXY_URL="socks5h://127.0.0.1:10808"

# 将 systemd 覆盖配置写入 /run 下的临时目录，系统重启后自动失效。
OVERRIDE_DIR="/run/systemd/system/nix-daemon.service.d"
OVERRIDE_FILE="$OVERRIDE_DIR/override.conf"

if [ "$(id -u)" -ne 0 ]; then
	echo "This script needs root privileges to modify systemd services."
	echo "Re-running with sudo..."
	# 使用 -E 保留环境变量，并用 exec 替换当前进程而不创建额外 shell 层级。
	exec sudo -E bash "$0" "$@"
fi

apply_proxy() {
	local proxy_url="$1"
	echo "--> Setting Nix daemon proxy to: $proxy_url"

	mkdir -p "$OVERRIDE_DIR"

	# 同时设置大写和小写代理环境变量，以兼容区分大小写的客户端。
	cat <<EOF >"$OVERRIDE_FILE"
[Service]
Environment="HTTPS_PROXY=$proxy_url" "HTTP_PROXY=$proxy_url" "ALL_PROXY=$proxy_url"
Environment="https_proxy=$proxy_url" "http_proxy=$proxy_url" "all_proxy=$proxy_url"
EOF

	echo "--> Reloading systemd daemon..."
	systemctl daemon-reload

	echo "--> Restarting nix-daemon service..."
	systemctl restart nix-daemon

	echo "✅ Proxy has been successfully set."
}

clear_proxy() {
	if [ -f "$OVERRIDE_FILE" ]; then
		echo "--> Clearing Nix daemon proxy configuration..."
		rm -f "$OVERRIDE_FILE"
		# 目录非空时保留其余覆盖文件并忽略 rmdir 错误。
		rmdir "$OVERRIDE_DIR" 2>/dev/null || true

		echo "--> Reloading systemd daemon..."
		systemctl daemon-reload

		echo "--> Restarting nix-daemon service..."
		systemctl restart nix-daemon

		echo "✅ Proxy has been successfully cleared."
	else
		echo "ℹ️ No active proxy configuration found. Nothing to do."
	fi
}

case "$1" in
http)
	apply_proxy "$HTTP_PROXY_URL"
	;;
socks)
	apply_proxy "$SOCKS_PROXY_URL"
	;;
off | clear)
	clear_proxy
	;;
*)
	echo "Usage: $(basename "$0") {http|socks|off}"
	echo
	echo "  http      Set nix-daemon to use HTTP proxy ($HTTP_PROXY_URL)"
	echo "  socks     Set nix-daemon to use SOCKS5 proxy ($SOCKS_PROXY_URL)"
	echo "  off       Clear any proxy settings for nix-daemon"
	exit 1
	;;
esac
