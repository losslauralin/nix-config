# 启用 nftables 作为防火墙后端，仅供主机按需引入。
# 使用 Docker 或 libvirt 等依赖 iptables 的组件时需要单独验证。
{
  lossilk.networking._.nftables.nixos.networking.nftables.enable = true;
}
