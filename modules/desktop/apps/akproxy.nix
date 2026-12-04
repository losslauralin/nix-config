# akproxy 把 Codex、Claude、Gemini、Kimi 等已有订阅接到只认 OpenAI 接口的编程工具上，
# 在用户态启动本地代理，界面负责上游登录和开关服务。
#
# 包由上游 flake 提供，本仓库不再维护本地打包：本文件声明 akproxy input（pin 到 ab4f8d6），
# 把上游 overlays.default 注入宿主 nixpkgs，消费 `pkgs.akproxy`（Wails v3 外壳 + GTK4/WebKitGTK 6.0 窗口）。
# 上游 overlay 用 final 的 callPackage 构建其 nix/package.nix，因此全程一套 nixpkgs；不消费
# inputs.akproxy.packages.<system>.akproxy，那会用 akproxy 自带的 devenv-nixpkgs/rolling 引入第二套 nixpkgs。
# input 的 nixpkgs 走 follows：上游没有 CI 构建产物，follows 只减少 flake.lock 的节点规模，不为 binary cache 让步。
# 包不在 pkgs/by-name 下，故写 `pkgs.akproxy` 而非 `pkgs.local.akproxy`——pkgs.local 只导出 pkgs/by-name/*。
# 产物 version 由上游按自身 rev 推导，形如 0-unstable-<shortRev>。
#
# 本切面为混合切面：nixos 部分注入 overlay，homeManager 部分安装软件包。
# 由宿主 includes 引入（modules/hosts/mechrevo-nixos-noctalia/default.nix），homeManager 部分经
# loss 的 den.batteries.host-aspects 投影给用户，不要在用户 includes 里重复包含。
# 本切面只安装软件包，不生成配置文件：上游登录凭据、账号目录和端口设置由应用保存在自身 XDG 目录中，
# 与 obsidian.nix、pulse.nix 的配置策略一致。
# 界面是 WebKitGTK 应用，依赖宿主已包含的 desktop._.platform._.gstreamer 提供媒体组件。
# 代理进程由用户启动的 GUI 管理，不注册 systemd 服务，因此不需要 nixos 级配置。
{inputs, ...}: {
  flake-file.inputs.akproxy = {
    url = "github:losslauralin/akproxy/ab4f8d66fe58a328aab9b0eb1cf253020c104764";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.desktop._.apps._.akproxy = {
    nixos.nixpkgs.overlays = [
      inputs.akproxy.overlays.default
    ];

    homeManager = {pkgs, ...}: {
      home.packages = [
        pkgs.akproxy
      ];
    };
  };
}
