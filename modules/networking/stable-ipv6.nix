# 启用稳定 IPv6 地址策略，关闭临时地址和隐私扩展。
# 该设置便于服务发现和 SSH 连接，但会降低地址隐私性。
{
  lossilk.networking._.stable-ipv6.nixos.networking.tempAddresses = "disabled";
}
