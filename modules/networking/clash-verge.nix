# 配置 Clash Verge Rev GUI 客户端并启用 TUN 模式。
# 本机 /nix/store 以 ro,nosuid 挂载，setuid 方案必然失败。
# 因此特权操作改由 NixOS 模块提供的 root 服务 clash-verge-service 执行，其 socket 授权给 users 组。
# tunMode 负责授予 TUN 和 DNS 所需的 capabilities，并将 rp_filter 设为 loose。
{
  lossilk.networking._.clash-verge.nixos.programs.clash-verge = {
    enable = true;
    serviceMode = true; # 由 root 特权服务负责创建 TUN 网卡、修改路由和配置系统代理。
    tunMode = true; # 授予 TUN 所需 capabilities 并将 net.ipv4.conf.*.rp_filter 设为 loose。
    autoStart = true; # 通过 XDG autostart 随桌面会话自动启动。
  };
}
