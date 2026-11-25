# lossilk.ai._.eta._.host 将 eta host 配置为常驻 user service。
# 上游仓库位于 https://github.com/0xfe-project/eta。
#
# 本地包 pkgs/by-name/eta-host 只能运行在启用了 programs.nix-ld 的主机上。
# Bun 单文件可执行文件不能执行 patchelf，需要 nix-ld 提供 ld-linux。
# 完整原因见该包定义文件头部注释。
#
# 上游将数据目录硬编码为 $HOME/.eta，自托管文档写明 "there is no switch"。
# user service 的 HOME 为 /home/loss，因此不需要 StateDirectory。
# 不要改为使用 /var/lib/eta 的系统服务，那会指向另一份数据。
#
# 服务只监听 127.0.0.1，仅供本机访问。
# 绑定非 loopback 地址时，host 会启用 token 鉴权，默认路径为
# <数据目录>/access-token，并在首次启动时生成。
# 本机访问不需要这层鉴权，需要跨主机访问时再修改 ExecStart。
#
# desktop.nix 对应桌面客户端，客户端不运行 host，直接连接此处的 8787 端口。
{inputs, ...}: {
  lossilk.ai._.eta._.host.homeManager = {
    pkgs,
    config,
    lib,
    ...
  }: let
    eta = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.eta-host;
  in {
    home.packages = [eta];

    systemd.user.services.eta = {
      Unit = {
        Description = "eta host";
        After = ["network-online.target"];
      };
      Service = {
        ExecStart = "${eta}/bin/eta-host --host 127.0.0.1 --port 8787";
        # systemd 不会继承 shell 的 PATH。
        # 用户 profile 中的 claude、codex、pi 等命令以及 agent 所需的 git 和 gh 必须显式传入。
        Environment = [
          "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin:${lib.makeBinPath [pkgs.bash pkgs.git pkgs.gh pkgs.curl]}"
        ];
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install.WantedBy = ["default.target"];
    };
  };
}
