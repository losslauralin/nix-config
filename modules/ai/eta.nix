# lossilk.ai._.eta —— eta host: 一个常驻 user service + 一个 PWA 窗口。
# 上游: https://github.com/0xfe-project/eta
#
# 包是本地的重打包 (pkgs/by-name/eta), 只能跑在开了 programs.nix-ld 的机器上:
# Bun 的单文件可执行不能 patchelf, 靠 nix-ld 供给 ld-linux。理由写在那个
# derivation 的文件头。
#
# 数据目录由上游写死成 $HOME/.eta (自托管文档: "there is no switch")。user
# service 的 HOME 就是 /home/loss, 所以不需要 StateDirectory, 也不要改成
# /var/lib/eta 那种系统服务 —— 那是另一份数据, 不是这一份。
#
# 监听 127.0.0.1: 上游默认就是 loopback (README 里的 `--host tailscale` 只是它
# 推荐的部署方式之一, 不是默认值)。绑非 loopback 会自己开 token 门, 本机自用
# 不需要。要跨机器用再改 ExecStart, 那属于使用者的选择。
#
# PWA: 上游 web 自带 manifest.webmanifest (display: standalone) 和 sw.js,
# 而 http://127.0.0.1 属于 secure context, 所以本机直接可装。声明式能给的是
# `--app=` 的等价窗口; 真正 "Install app" 那一步在 chrome 的 profile 里, 不是
# Nix 能生成的。
{inputs, ...}: {
  lossilk.ai._.eta.homeManager = {
    pkgs,
    config,
    lib,
    ...
  }: let
    eta = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.eta;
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

    # 独立 user-data-dir: token cookie 与日常浏览器隔开, 窗口也就只是一个应用窗口。
    # 这里故意取未 override 的 google-chrome: VA-API 那个 override 是给视频的,
    # 聊天界面用不到 (见 desktop/browsers/chrome.nix)。
    xdg.desktopEntries.eta = {
      name = "Eta";
      genericName = "Always-on agents";
      comment = "eta host 的 Web 应用, 以独立窗口打开";
      exec = "${pkgs.google-chrome}/bin/google-chrome-stable --app=http://127.0.0.1:8787 --class=Eta --ozone-platform-hint=auto --user-data-dir=${config.xdg.dataHome}/eta/pwa";
      icon = "${eta}/share/icons/hicolor/1024x1024/apps/eta.png";
      categories = ["Development" "Utility"];
      terminal = false;
    };
  };
}
