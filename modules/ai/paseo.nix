# Paseo 是自托管的 AI coding agent 界面，包含 daemon 和客户端两部分。
# 上游仓库位于 https://github.com/getpaseo/paseo。
#
# 拆分为两个切面，因为两部分的作用域不同:
#
#   1. ai._.paseo-daemon 为 host 级 daemon 常驻服务，负责管理 codex、claude、pi 等
#      agent 进程。它必须以 loss 用户运行，因为 ~/.codex/config.toml 和 claude
#      settings 等凭证与配置均为用户私有，使用默认的 paseo 系统用户无法读取。
#      上游 module 的 inheritUserEnvironment 会在 user != "paseo" 时自动将
#      loss 的 profile PATH 注入 agent 进程。
#
#   2. ai._.paseo 为 user 级 Home Manager Electron 客户端，仅由带桌面的 host 显式
#      include。
#
# daemon 使用 nixpkgs 的 pkgs.paseo，包含 daemon、CLI 和 web UI，且有官方缓存。
# desktop 使用本地预编译包 pkgs/by-name/paseo-desktop。
# NixOS module 复制在本目录的 _paseo-module.nix 中。
# 上游 module 默认绑定其自带的包，直接引用需要手动同步版本，复制后两边均由
# nixpkgs 驱动，完整原因见 _paseo-module.nix 文件头。
#
# desktop 与 daemon 之间的客户端和服务端协议版本由 just paseo-check 检查。
# 两者使用各自的升级命令，版本错位属于常见状态，该检查只报告差异，不自动升级。
{
  inputs,
  # den 尖括号语法要求词法作用域中存在 __findFile。
  # deadnix 已配置 no-underscore=true，因此不会移除该参数。
  __findFile,
  ...
}: {
  lossilk.ai._.paseo-daemon = {
    nixos = {pkgs, ...}: {
      # _paseo-module.nix 是上游 module 的精简副本，所用包来自 nixpkgs，原因见该文件头部注释。
      imports = [./_paseo-module.nix];

      services.paseo = {
        enable = true;
        # 使用 nixpkgs 提供的 pkgs.paseo，其中已包含 daemon 的 bin/paseo-server、
        # CLI bin/paseo 和 daemon web UI。
        # 该包版本跟随上游 release tag，且有官方二进制缓存，无需在本地构建 npm 依赖 FOD。
        # module 的 ExecStart 指向 ${cfg.package}/bin/paseo-server，路径一致。
        package = pkgs.paseo;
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

  # desktop 使用本地预编译包 pkgs/by-name/paseo-desktop。
  # 上游源码构建需要一个 2.9 GiB 的 npm 缓存 FOD，其哈希取决于整棵 node_modules 树，
  # 上游更新任意一个 npm 包都会触发全量重新下载。完整原因见该包文件头注释。
  lossilk.ai._.paseo.homeManager = {pkgs, ...}: {
    home.packages = [
      # 此处引用外层切面函数绑定的 inputs.self.packages，因为 class module 无法直接
      # 获取 inputs，写法与 modules/desktop/input/fcitx5-rime-wanxiang.nix 相同。
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.paseo-desktop
    ];
  };
}
