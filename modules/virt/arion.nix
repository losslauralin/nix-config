# arion —— docker-compose 的 Nix 前端 (用 module 系统写 compose 文件, 支持镜像由
# Nix 构建), 在本仓库只作为交互式 CLI 保留。
#
# 此前它替 ai._.axonhub._.local 起容器; 那条捆绑已拆: axonhub 现在是一个手动启动的
# GUI app, 容器层不再参与。这里只保证 `arion up -d` 在会话里能跑起来 —— 它需要一个
# docker 兼容的 socket, 而 rootful podman 的 /run/docker.sock 就是那个。
#
# 混合切面: nixos 半边是机器全局 (socket + podman 组), home 半边是包。按仓库既定
# 形态 include 在宿主上, homeManager 半边由 loss 的 den.batteries.host-aspects 投影。
{lossilk, ...}: {
  lossilk.virt._.arion = {
    includes = [
      lossilk.virt._.podman
    ];

    nixos = {
      virtualisation.podman.dockerSocket.enable = true;
      virtualisation.podman.defaultNetwork.settings.dns_enabled = true;
      # compose 通过该 socket 建容器, 用户得进 podman 组才连得上
      users.users.loss.extraGroups = ["podman"];
    };

    homeManager = {pkgs, ...}: {
      # docker-client 提供 `docker` 那套 CLI 名称; arion 只是把 compose 命令转给它。
      # 用 nixpkgs 的 arion (与上游 0.2.2.0 同版): flake input 那份的构建会跑自带
      # 测试, 测试 eval 26.11 已移除的 services.journald.console, 整机构建会挂。
      home.packages = [pkgs.arion pkgs.docker-client];
    };
  };
}
