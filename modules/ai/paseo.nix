# Paseo 是自托管的 AI coding agent 界面，包含 daemon、CLI 和桌面客户端。
# 上游仓库位于 https://github.com/getpaseo/paseo。
#
# 两端统一使用本地包 pkgs/by-name/paseo（从上游 .deb 打包并导出 paseo-desktop、
# paseo 与 paseo-server），避免 nixpkgs 的 pkgs.paseo 滞后于桌面客户端导致协议错位，
# 也不必引入 2.9 GiB 的 monorepo npmDeps FOD。
#
# 拆分为两个切面，因为两者负责不同的生命周期与作用域:
#
#   1. ai._.paseo-daemon 为可选的 host 级 systemd 常驻服务，负责在桌面窗口关闭后
#      继续托管 codex、claude、pi 等 agent 进程及 web UI。
#      它必须以 loss 用户运行，因为 ~/.codex/config.toml 和 claude settings 等
#      凭证均为用户私有，默认的 paseo 系统用户无法读取。
#      若希望完全由桌面应用自行拉起并管理本地 daemon 生命周期，从宿主的 includes
#      中移除 ai._.paseo-daemon 即可。
#
#   2. ai._.paseo 为 user 级 Home Manager 切面，安装一体化本地包 pkgs.local.paseo
#      （提供 paseo-desktop、paseo CLI 与桌面入口），仅由带桌面的宿主显式 include。
{
  lossilk.ai._.paseo-daemon = {
    nixos = {pkgs, ...}: {
      # _paseo-module.nix 是上游 module 的精简副本；此处将 package 覆盖为本地 pkgs.local.paseo。
      imports = [./_paseo-module.nix];

      services.paseo = {
        enable = true;
        # 使用本地 pkgs.local.paseo 提供的 bin/paseo-server，与桌面端共享同一个 .deb 版本。
        package = pkgs.local.paseo;
        # 必须以真实用户运行，默认的 paseo 系统用户无法读取 loss 的 agent 凭证。
        user = "loss";
        group = "users";
        # dataDir 默认值按 user != "paseo" 推导成 ~/.paseo，留空即使用默认值。
        # 监听地址保持上游默认值 127.0.0.1:6767，仅供本机访问，不开放防火墙端口。
        #
        # relay 通过上游 app.paseo.sh 中继传输，用于手机配对和设备绑定。
        # 该项必须在启动期配置，module 据此决定 ExecStart 是否附带 --no-relay，
        # 优先级高于运行时配置。
        # 设为 false 会导致客户端的启用中继开关报 handler_error，提示
        # "Relay is controlled by a daemon launch override"。
        # 关闭后无法使用中继配对，仅在纯本机使用时设为 false。
        relay.enable = true;
        # daemon 自带的 web UI 默认关闭，config.ts 中的 resolveWebUiConfig 默认返回 false。
        # 开启后可在桌面客户端之外提供浏览器入口，便于在同一主机切换设备，或在 Electron
        # 客户端异常时作为备用入口，无需安装额外软件。
        environment.PASEO_WEB_UI_ENABLED = "true";
      };
    };
  };

  lossilk.ai._.paseo.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.local.paseo
    ];
  };
}
