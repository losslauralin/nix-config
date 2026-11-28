# akproxy 把 Codex、Claude、Gemini、Kimi 等已有订阅接到只认 OpenAI 接口的编程工具上，
# 在用户态启动本地代理，界面负责上游登录和开关服务。
#
# 该包来自仓库本地的 pkgs/by-name/akproxy，由上游源码构建（Wails v3 外壳 + GTK4/WebKitGTK 6.0 窗口），
# 只能源码构建的原因、前端 pnpm 依赖与 Go 模块的取源方式都记录在该 derivation 里。
# 与 pulse.nix、mygo-music.nix 一致，消费本地包时显式写 `pkgs.local.akproxy`，不用 `pkgs.akproxy`。
#
# 本切面只安装软件包，不生成配置文件：上游登录凭据、账号目录和端口设置由应用保存在自身 XDG 目录中，
# 与 obsidian.nix、pulse.nix 的配置策略一致。
# 界面是 WebKitGTK 应用，依赖宿主已包含的 desktop._.platform._.gstreamer 提供媒体组件。
# 代理进程由用户启动的 GUI 管理，不注册 systemd 服务，因此不需要 nixos 级配置。
{
  lossilk.desktop._.apps._.akproxy.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.local.akproxy
    ];
  };
}
