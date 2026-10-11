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
# 包来源是分开的: daemon 取 nixpkgs 的 pkgs.paseo (daemon + CLI + web UI, 有
# Hydra 缓存); module 和 desktop 取上游 input (nixpkgs 两样都没有)。
{
  inputs,
  # den angle-bracket syntax needs __findFile in lexical scope.
  # deadnix is configured with no-underscore=true so it will not remove it.
  __findFile,
  ...
}: {
  lossilk.ai._.paseo-daemon = {
    nixos = {pkgs, ...}: {
      # 让本切面能被 nixos class 消费, 同时把上游 module 接进来。
      # module 来自上游 input, 包来自 nixpkgs —— 见 flake.nix 该 input 的注释。
      imports = [inputs.paseo.nixosModules.paseo];

      services.paseo = {
        enable = true;
        # 包取 nixpkgs: 它已打包 paseo (daemon 的 bin/paseo-server、CLI bin/paseo
        # 与 daemon web UI), 版本跟上游 release tag, 而且有 Hydra 缓存 ——
        # 不本地构建那套 npm 依赖 FOD。上游 module 的 ExecStart 用的正是
        # ${cfg.package}/bin/paseo-server, 两边对得上。
        package = pkgs.paseo;
        # 必须用真实用户: 默认的 paseo 系统用户拿不到 loss 的 agent 凭证。
        user = "loss";
        group = "users";
        # dataDir 默认值按 `user != "paseo"` 推导成 ~/.paseo, 留空即用默认。
        # 监听地址保持上游默认 (127.0.0.1:6767): 本机自用, 不开防火墙。
        #
        # relay: 走上游 app.paseo.sh 中继, 手机配对/绑定设备走的就是它。
        # 必须是启动期配置: 上游 module 据此生成 daemon 的启动覆盖
        # (PASEO_RELAY_ENABLED / relay flag), 优先级高于运行时配置。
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

  # desktop 借 pkgs.paseo 的 npmDeps, 所以 input 那棵树必须与 pkgs.paseo 同版 ——
  # 下面把它做成评估期断言 (错位就别想构建, 否则要先下完 2.5 GiB 的 npm FOD 再到
  # npm ci 那步才发现对不上)。两侧的驱动不对称: input 钉 tag, 只能手改; pkgs.paseo
  # 跟着 nixpkgs 走, `just up all` 一动就变 —— 对齐走 `just paseo-align` / `just up`,
  # 见 scripts/paseo-pins.sh。
  lossilk.ai._.paseo.homeManager = {pkgs, ...}: {
    home.packages = [
      # 断言只能待在这个元素里, 不能提到模块顶层: pkgs 来自 _module.args, 而它要问
      # config —— 模块形状还没定下来时取 pkgs 就直接无限递归。列表元素是惰性的, 到
      # 构建 profile 时才强制, 那时 config 早算完了。
      (let
        # input 那棵树的版本 = flake.nix 里钉的那个 tag (desktop 的 version 取自它
        # 自己的 package.json)。
        desktop = inputs.paseo.packages.${pkgs.stdenv.hostPlatform.system}.desktop;
      in
        if desktop.version != pkgs.paseo.version
        then
          throw ''
            paseo input 与 nixpkgs 的 pkgs.paseo 版本错位: input 是 v${desktop.version}, pkgs.paseo 是 ${pkgs.paseo.version}。
            desktop 从 pkgs.paseo 借 npmDeps (上游 desktop-package.nix 的 `inherit (paseo) npmDeps`), 上游把
            "Same lockfile, same content" 写成前提 —— 错版时 npm ci 对不上, 而构建要先下完 2.5 GiB 的
            npm FOD 才走到那一步。修法: just paseo-align (改 flake.nix 里 paseo input 的 tag 并重锁),
            或者让 just up 自动对齐。
          ''
        else
          # override 的是 `paseo` 这个**参数**, 不是启动参数。上游 desktop-package.nix
          # 只从它取 `inherit (paseo) npmDeps`, 换成 nixpkgs 那份就等于复用
          # `paseo-<版本>-npm-deps` 这个已缓存的 FOD, 不必在本地把整套 npm 依赖重建
          # 一遍。前提是版本一致 —— 就是上面断言在守的东西。
          #
          # 别顺手往 launcher 上加 flag: 上游 wrapper 是
          #   exec electron <app-path> --no-sandbox --class=paseo-desktop "$@"
          # 而 --add-flags 只会拼到整条命令行的末尾 (= app 路径之后)。Electron 只
          # 解析 app 路径**之前**的 Chromium switch, 之后的全部透传给 app —— 加
          # --ozone-platform=wayland 就是这样让 GUI 完全起不来的。
          desktop.override {
            inherit (pkgs) paseo;
          })
    ];
  };
}
