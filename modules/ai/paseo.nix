# Paseo — 自托管的 AI coding agent 界面 (daemon + 客户端)。
# 上游: https://github.com/getpaseo/paseo
#
# 两个切面, 因为两半的作用域不同:
#
#   1. `ai._.paseo-daemon` — daemon 常驻服务, 管 agent 进程 (codex/claude/pi...),
#      **host 级**。它必须跑在 loss 用户下: agent 用到的凭证与配置
#      (~/.codex/config.toml、claude 的 settings) 都是 per-user 的, 跑成默认的
#      paseo 系统用户就取不到。上游 module 的 inheritUserEnvironment 会在
#      user != "paseo" 时自动把 loss 的 profile PATH 注入 agent 进程, 正好配合。
#
#   2. `ai._.paseo` — Electron 客户端, **user 级**(HM), 只由有桌面的 host
#      显式 include。
#
# 包来源: daemon 取 nixpkgs 的 pkgs.paseo (daemon + CLI + web UI, 有官方缓存);
# desktop 取本地的预编译包 pkgs/by-name/paseo-desktop。NixOS module 抄在本目录的
# _paseo-module.nix —— 上游那个 module 默认绑它自己的包, 借用就要同步版本,
# 抄进来则两边都只由 nixpkgs 驱动 (文件头写了完整理由)。
#
# 剩下的同版关系只有 desktop 与 daemon (客户端/服务端协议), 由 `just paseo-check`
# 看着: 两者各有各的升级命令, 错位是常态, 检查只报告不动手。
{
  inputs,
  # den angle-bracket syntax needs __findFile in lexical scope.
  # deadnix is configured with no-underscore=true so it will not remove it.
  __findFile,
  ...
}: {
  lossilk.ai._.paseo-daemon = {
    nixos = {pkgs, ...}: {
      # module 是本仓库的精简副本, 包来自 nixpkgs —— 见 _paseo-module.nix 文件头。
      imports = [./_paseo-module.nix];

      services.paseo = {
        enable = true;
        # 包取 nixpkgs: 它已打包 paseo (daemon 的 bin/paseo-server、CLI bin/paseo
        # 与 daemon web UI), 版本跟上游 release tag, 而且有官方缓存 ——
        # 不本地构建那套 npm 依赖 FOD。module 的 ExecStart 用的正是
        # ${cfg.package}/bin/paseo-server, 两边对得上。
        package = pkgs.paseo;
        # 必须用真实用户: 默认的 paseo 系统用户拿不到 loss 的 agent 凭证。
        user = "loss";
        group = "users";
        # dataDir 默认值按 `user != "paseo"` 推导成 ~/.paseo, 留空即用默认。
        # 监听地址保持上游默认 (127.0.0.1:6767): 本机自用, 不开防火墙。
        #
        # relay: 走上游 app.paseo.sh 中继, 手机配对/绑定设备走的就是它。
        # 必须是启动期配置: module 据此决定 ExecStart 带不带 --no-relay,
        # 优先级高于运行时配置。
        # 设成 false 会让客户端的"启用中继"开关报 handler_error
        # (Relay is controlled by a daemon launch override) —— 关掉就等于
        # 放弃中继配对, 纯本机使用才这么做。
        relay.enable = true;
        # daemon 自带的 web UI, 默认关闭 (config.ts 的 resolveWebUiConfig 落到
        # false)。桌面客户端之外再开一个浏览器入口: 同一台机器上换设备、或
        # Electron 出问题时的退路, 都不用另装东西。
        environment.PASEO_WEB_UI_ENABLED = "true";
      };
    };
  };

  # desktop 取本地的预编译包 (pkgs/by-name/paseo-desktop): 上游的源码构建要一个
  # 2.9 GiB 的整包 npm 缓存 FOD, 而它的键是整棵 node_modules 树的 hash —— 上游
  # 动一个 npm 包就得全量重下。那个包文件头写了完整理由。
  lossilk.ai._.paseo.homeManager = {pkgs, ...}: {
    home.packages = [
      # 走 inputs.self.packages: class module 拿不到 inputs, 这里的 inputs 是外层
      # 切面函数绑的 (同 modules/desktop/input/fcitx5-rime-wanxiang.nix)。
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.paseo-desktop
    ];
  };
}
