# lossilk.ai._.eta._.host —— eta host: 一个常驻 user service。
# 上游: https://github.com/0xfe-project/eta
#
# 包是本地的重打包 (pkgs/by-name/eta-host), 只能跑在开了 programs.nix-ld 的机器上:
# Bun 的单文件可执行不能 patchelf, 靠 nix-ld 供给 ld-linux。理由写在那个
# derivation 的文件头。
#
# 数据目录由上游写死成 $HOME/.eta (自托管文档: "there is no switch")。user
# service 的 HOME 就是 /home/loss, 所以不需要 StateDirectory, 也不要改成
# /var/lib/eta 那种系统服务 —— 那是另一份数据, 不是这一份。
#
# 监听 127.0.0.1: 上游默认就是 loopback (README 里的 --host tailscale 只是它
# 推荐的部署方式之一, 不是默认值)。绑非 loopback 会自己开 token 门, 本机自用
# 不需要。要跨机器用再改 ExecStart, 那属于使用者的选择。
#
# 桌面客户端是另一半 (desktop.nix): 它自己不跑 host, 连的就是这里的 8787。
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
        # systemd 不吃 shell 的 PATH: 用户 profile (claude/codex/pi 那些) 和
        # agent 要用的 git/gh 都得显式给。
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
