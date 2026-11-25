# 启用 WireGuard 内核和脚本后端支持。
# 此切面只启用基础框架，不声明任何 VPN peer。
{
  lossilk.networking._.wireguard.nixos.networking.wireguard.enable = true;
}
