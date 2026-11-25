# lossilk.ai._.eta._.desktop 是 eta 的桌面客户端，只连接 host，不运行 host。
#
# 当前未加入 default.nix 的 includes，桌面入口由 pwa.nix 的 PWA 条目提供。
# 保留而不删除的原因如下:
#   * 上游 desktop-v* 仍在发版，最新为 desktop-v0.1.0-rc.10。保留此切面后，在
#     default.nix 的 includes 中加回一行即可切回 GTK4 客户端。
#   * 删除后会丢失 pkgs/by-name/eta-desktop 的打包细节，包括 nsh 生成的 20 项目录
#     结构、普通 ELF 需要 patchelf 而 Bun 单文件启动器不能 patchelf 的差异，以及
#     不覆盖上游 dev.eta.client.desktop 的处理。
#   * 未被 include 时，这个 lambda 不会被求值，不产生 store 体积或构建成本。
# 对应的本地包 pkgs/by-name/eta-desktop 同样未安装但保留，原因相同。
#
# 本切面不额外编写桌面入口，因为上游发行归档已包含入口文件。
# eta-desktop-linux-x64.tar.gz 解压后包含 App 目录、dev.eta.client.desktop 和
# dev.eta.client.png，由 nsh 的 package_linux 生成。
# 上游 docs/release.md 的 "Desktop app" 表注明产物包含 "App directory and desktop
# entry"，并由 pkgs/by-name/eta-desktop 安装到 $out/share/applications 和
# $out/share/icons。
# 若在此再写一条入口，launcher 中会出现两个名为 Eta 的条目。
#
# 数据目录与 host.nix 中的命令行版本共用 ~/.eta。
# 连接配置单独保存在 ~/.local/share/dev.eta.desktop/stable/connection.json。
{inputs, ...}: {
  lossilk.ai._.eta._.desktop.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.eta-desktop
    ];
  };
}
