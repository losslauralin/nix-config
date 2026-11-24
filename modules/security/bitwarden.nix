{den, ...}: {
  lossilk.security._.bitwarden = {
    includes = [(den.batteries.insecure ["electron-39.8.10"])];
    homeManager = {pkgs, ...}: {
      # 三个 Bitwarden 客户端各走一条路, 各自登录、不共享登录态 (存储目录互不相通):
      #   bitwarden-desktop  桌面 GUI
      #   rbw                脚本 / agent 侧的 credential source (见下)
      #   bw (bitwarden-cli) Noctalia 的 bitwarden 插件, 后端是插件自己起的
      #                      `bw serve --hostname 127.0.0.1 --port 8087`
      # wtype 是那个插件 Autotype 按钮的依赖: 它把解出来的字段敲进当前窗口。
      home.packages = [
        pkgs.bitwarden-desktop
        pkgs.pinentry-curses
        pkgs.bitwarden-cli
        pkgs.wtype
      ];
      programs.rbw = {
        enable = true;
        # 0 = never auto-lock. Non-interactive consumers (e.g. pi's
        # `!rbw get ...` credential sources) have no tty for pinentry, so a
        # locked agent makes them fail with "command-failed".
        #
        # 一旦给 settings 赋了任何值, HM 就激活该子模块, 而 email 是必填项
        # (无默认值) —— 不存在"设了 settings 但不给 email"的状态。没写它会
        # 直接报 "was accessed but has no value defined" 挡住 eval。
        settings = {
          email = "lossilklauralin@gmail.com";
          lock_timeout = 0;
        };
      };
    };
  };
}
