# lossilk.ai._.eta._.desktop —— eta 的桌面客户端 (连 host, 不跑 host)。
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
