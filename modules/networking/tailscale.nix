# 提供基础的 tailnet 接入能力，使本机加入 tailnet 并允许 tailnet 内其他设备访问本机。
# serve、funnel 和 exit node 路由属于上层配置，不在此切面声明。
{
  lossilk.networking._.tailscale.nixos = {config, ...}: {
    services.tailscale = {
      enable = true;

      # nixpkgs 中 nixos/modules/services/networking/tailscale.nix 的 openFirewall 仅添加 networking.firewall.allowedUDPPorts = [41641] 以允许对端直连。
      # 该选项不会开放任何入站服务端口。
      openFirewall = true;

      # Do not let Tailscale overwrite /etc/resolv.conf with 100.100.100.100:
      # rule 5270 (table 52) outranks Karing's TUN hijack_dns rule 9003 (table 2022),
      # so external DNS queries bypass Karing and get poisoned by upstream ISP DNS.
      # Peers stay online and reachable via 100.x IPs.
      extraSetFlags = ["--accept-dns=false"];
    };

    # openFirewall 不会修改 trustedInterfaces。
    # 根据 nixpkgs 中 nixos/modules/services/networking/firewall-iptables.nix 的规则，nixos-fw 默认拒绝所有新入站连接。
    # 它仅按入站接口放行 trustedInterfaces，按目标端口放行 allowedTCPPorts 和 allowedUDPPorts。
    # 如果不将 tailscale 网卡加入 trustedInterfaces，手机在 tailnet 中因 allowPing 默认开启而只能 ping 通本机，无法连接 100.x 地址上的任何端口，包括 serve 监听的 443 端口。
    # 该设置的代价是 tailnet 内的所有设备都能访问本机任意端口。
    # 若需收窄权限，可删除此行，改用 networking.firewall.allowedTCPPorts 按端口放行。
    networking.firewall.trustedInterfaces = [config.services.tailscale.interfaceName];
  };
}
