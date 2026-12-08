# lossilk.desktop._.omasend 提供 omasend，即 LocalSend 协议的桌面客户端，本切面只装 app 表面
# （客户端本身，包定义在 pkgs/by-name/omasend），LocalSend 协议的 53317 端口由本切面负责开放。
#
# omasend 是 LocalSend 协议的官方互操作客户端，与 LocalSend 桌面端、手机端在同一局域网内双向可见，
# 可以互发文件和文字。它用 Rust 编写，界面为原生 GTK4，内置简体中文本地化。
#
# 消费本地包时显式写 `pkgs.local.omasend` 而不是 `pkgs.omasend`，与本仓库其它切面一致，
# 以明确区分本地 by-name 包和 nixpkgs 包（nixpkgs 里没有 omasend，但写法保持一致便于阅读）。
#
# 本切面只安装软件包，不生成配置文件：设备名、下载目录、收藏和传输历史都保存在应用自身的
# XDG 目录中并由应用维护，不由 Nix 管理，这与 pulse.nix、obsidian.nix 的配置策略一致。
{
  lossilk.desktop._.omasend = {
    # LocalSend 协议固定使用 53317，TCP 用于传输数据，UDP 用于组播发现。
    # nixpkgs 的 programs.localsend 模块（nixos/modules/programs/localsend.nix）在 enable 时
    # 同时做两件事：把包加进 environment.systemPackages，以及把 53317 写进
    # networking.firewall.allowedTCPPorts 和 allowedUDPPorts。
    # 这里不再启用该模块：它会把一个 AppImage 解包版的 LocalSend GUI 一起装上，与"更换 app 表面"矛盾。
    # 代价是端口那条规则得自己写——漏掉时别人发来的文件会被 nixos-fw 默认拒绝所有新入站连接的规则丢掉，
    # 而且不会有任何报错，所以端口必须显式声明在本切面里。
    nixos = _: {
      networking.firewall = {
        allowedTCPPorts = [53317];
        allowedUDPPorts = [53317];
      };
    };

    homeManager = {pkgs, ...}: {
      home.packages = [
        pkgs.local.omasend
      ];
    };
  };
}
