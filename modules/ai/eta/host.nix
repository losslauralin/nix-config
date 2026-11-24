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
# 绑 tailscale, 不绑 127.0.0.1: 手机和别的机器要连进来, 而回环地址在它们那边
# 指的是它们自己。绑非回环地址时 host 自己会开 token 门 (默认 <数据目录>/
# access-token, 首次启动生成), 所以这不是裸奔, 不必另加 --token-file。
#
# 代价 (v0.5.0-rc.5 apps/eta/src/main.ts): tailscale 没登录、还没拿到 tailnet 地址
# 时, host 解析 --host tailscale 就 exit 2, 于是 Restart=on-failure 每 3 秒重来,
# 直到 tailscaled 起来。开机时 After 只等 network-online.target, 这段重试是常态。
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
        ExecStart = "${eta}/bin/eta-host --host tailscale --port 8787";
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
