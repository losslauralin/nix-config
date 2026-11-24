# lossilk.ai._.eta._.desktop —— eta 的桌面客户端 (连 host, 不跑 host)。
#
# **现在没有挂进 includes**(见 default.nix): 入口由 pwa.nix 那条 PWA 桌面条目负责。
# 保留而不删的理由是成本不对称:
#   * 上游 desktop-v* 还在发版 (desktop-v0.1.0-rc.10 是最新), 留着这个切面, 想切回
#     GTK4 客户端只要在 default.nix 的 includes 里把它加回去, 一行。
#   * 删掉就得重新捡回 pkgs/by-name/eta-desktop 里那套东西: nsh 打包出来的 20 项
#     目录结构、两个 ELF 的区别 (普通 ELF 要 patchelf, Bun 单文件启动器不能碰)、
#     上游自带的 dev.eta.client.desktop 不能覆盖成第二份 Eta。那是几小时的活。
#   * 停装只是"不挂", 不产生任何 store 体积或构建成本: 没人 include, 这个 lambda
#     不会被求值。
# 一起停装的还有它的包 (pkgs/by-name/eta-desktop) —— 同样保留, 理由同上。
#
# 桌面入口不在这里手写: 上游发行自带。eta-desktop-linux-x64.tar.gz 解出来是 App
# 目录 + dev.eta.client.desktop + dev.eta.client.png (nsh 的 package_linux 打包时
# 一并写, docs/release.md 的「Desktop app」表也写明是 "App directory and desktop
# entry"), 由 pkgs/by-name/eta-desktop 装进 $out/share/applications 与
# $out/share/icons。再手写一个, launcher 里就是两个都叫 Eta 的项。
#
# 数据目录与命令行那份共用 ~/.eta (见 host.nix); 连接方式另存于
# ~/.local/share/dev.eta.desktop/stable/connection.json。
{inputs, ...}: {
  lossilk.ai._.eta._.desktop.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.eta-desktop
    ];
  };
}
