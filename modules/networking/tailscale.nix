# tailnet 接入的最低一层: 加入 tailnet, 并允许 tailnet 内访问本机。
# serve / funnel / exit node 路由属于上层, 不在这里。
{
  lossilk.networking._.tailscale.nixos = {config, ...}: {
    services.tailscale = {
      enable = true;

      # 只加 networking.firewall.allowedUDPPorts = [41641], 让对端能直连;
      # 一个入站服务端口都不放 (nixpkgs nixos/modules/services/networking/
      # tailscale.nix 的 openFirewall 就这一句)。
      openFirewall = true;
    };

    # openFirewall 不碰 trustedInterfaces。nixos-fw 默认拒绝一切新入站连接, 只
    # 按 -i 放行 trustedInterfaces、按 dport 放行 allowedTCP/UDPPorts
    # (nixpkgs nixos/modules/services/networking/firewall-iptables.nix)。
    # 少了这一行, 手机在 tailnet 上只能 ping 通本机 (allowPing 默认开): 100.x
    # 地址上的任何端口都连不上, serve 的 443 也一样。
    # 代价是 tailnet 内任何设备都能连本机任意端口; 想收窄就删掉这行, 改为按端口
    # 写 networking.firewall.allowedTCPPorts。
    networking.firewall.trustedInterfaces = [config.services.tailscale.interfaceName];
  };
}
