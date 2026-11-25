# arion 是 docker-compose 的 Nix 前端，可使用模块系统编写 compose 文件并支持由 Nix 构建镜像。
# 本仓库仅将其作为交互式命令行工具保留。
#
# 此前 arion 用于启动 ai._.axonhub._.local 的容器，现已解绑。
# axonhub 已改为手动启动的桌面应用，不再依赖容器层。
# 此切面仅确保 `arion up -d` 在交互会话中可用。
# arion 依赖兼容 Docker 的 socket，由 rootful podman 提供 /run/docker.sock。
#
# 此模块为混合切面。nixos 部分配置机器全局的 socket 和 podman 用户组，homeManager 部分安装软件包。
# 按仓库约定由宿主引入该切面，homeManager 部分经 loss 的 den.batteries.host-aspects 投影给用户。
{lossilk, ...}: {
  lossilk.virt._.arion = {
    includes = [
      lossilk.virt._.podman
    ];

    nixos = {
      virtualisation.podman.dockerSocket.enable = true;
      virtualisation.podman.defaultNetwork.settings.dns_enabled = true;
      # compose 通过上述 socket 创建容器，用户需加入 podman 组才能连接。
      users.users.loss.extraGroups = ["podman"];
    };

    homeManager = {pkgs, ...}: {
      # docker-client 提供 `docker` 命令行接口，arion 将 compose 命令转发给它执行。
      # 此处使用 nixpkgs 中的 arion，版本与上游 0.2.2.0 一致。
      # 上游 flake input 的构建会执行自带测试，这些测试会评估 26.11 已移除的
      # services.journald.console，导致整机构建失败。
      home.packages = [pkgs.arion pkgs.docker-client];
    };
  };
}
