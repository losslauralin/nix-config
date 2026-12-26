# lossilk.desktop._.apps._.rimarcho 安装 RimArcho（RimWorld 启动器与 Mod 管理器）。
#
# 软件包位于仓库本地的 pkgs/by-name/rimarcho，重打包上游 release 的 Linux .tar.gz，
# 避免上游 flake 的 buildGoModule 每次更新都下载 Go 模块并重新编译。
# Archo Monitor 通过 Steam Workshop 订阅获取，不在 nix 包内安装或复制。
{...}: {
  lossilk.desktop._.apps._.rimarcho.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.local.rimarcho
    ];
  };
}
