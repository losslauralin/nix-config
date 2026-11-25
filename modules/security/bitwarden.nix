{den, ...}: {
  lossilk.security._.bitwarden = {
    includes = [(den.batteries.insecure ["electron-39.8.10"])];
    homeManager = {pkgs, ...}: {
      # 三个 Bitwarden 客户端使用各自的存储目录，需要分别登录，不共享登录状态：
      #   bitwarden-desktop 提供桌面 GUI。
      #   rbw 作为脚本和 agent 的凭据来源，配置见下方 programs.rbw。
      #   bitwarden-cli 提供 bw 命令，供 Noctalia 的 bitwarden 插件启动后端服务
      #   `bw serve --hostname 127.0.0.1 --port 8087`。
      # wtype 为该插件的 Autotype 按钮提供依赖，负责将解密后的字段输入当前窗口。
      home.packages = [
        pkgs.bitwarden-desktop
        pkgs.pinentry-curses
        pkgs.bitwarden-cli
        pkgs.wtype
      ];
      programs.rbw = {
        enable = true;
        # lock_timeout 设为 0 表示永不自动锁定。非交互式调用方例如 pi 的
        # `!rbw get ...` 凭据命令没有 tty 可运行 pinentry，agent 锁定会导致它们返回 "command-failed"。
        #
        # 只要给 settings 赋值，Home Manager 就会激活该子模块，其中的 email 为必填项且无默认值。
        # 不能在设置 settings 时省略 email，否则会触发 "was accessed but has no value defined" 并导致评估失败。
        settings = {
          email = "lossilklauralin@gmail.com";
          lock_timeout = 0;
        };
      };
    };
  };
}
