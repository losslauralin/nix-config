# lossilk.desktop._.apps._.rimarcho 安装 RimArcho（RimWorld 启动器与 Mod 管理器）。
#
# 软件包位于仓库本地的 pkgs/by-name/rimarcho，重打包上游 release 的 Linux .tar.gz，
# 避免上游 flake 的 buildGoModule 每次更新都下载 Go 模块并重新编译。
# 发行包内含 archo（TUI/CLI/MCP）、rimarcho（GTK 窗口）和 monitor/ArchoMonitor。
# 上游安装说明要求用 RIMARCHO_MONITOR 指向 Monitor 目录（直接包含 About/About.xml 与
# 1.5/1.6/1.7 的 Assemblies/ArchoMonitor.dll，见 internal/app/monitor.go），
# 这里指向本地包安装到该 store 路径下的目录。
{...}: {
  lossilk.desktop._.apps._.rimarcho.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.local.rimarcho
    ];

    home.sessionVariables.RIMARCHO_MONITOR = "${pkgs.local.rimarcho}/share/rimarcho/monitor/ArchoMonitor";
  };
}
