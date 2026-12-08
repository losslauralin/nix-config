# lossilk.desktop._.apps._.disktree 配置 Disktree 磁盘空间可视化浏览器。
# Disktree 扫描目录后按大小画成嵌套 treemap，侧栏显示当前目录内容和剩余空间，
# 支持标记后移到系统回收站或永久删除。
#
# 该软件包来自仓库本地的 pkgs/by-name/disktree，重打包上游发布的 Linux .tar.gz。
# 不采用源码构建的原因、nsh 运行时对 `nsh/` 同级目录的定位规则、NEEDED 库清单的来源
# 以及自更新在 Nix 下为何失效，均记录在该 derivation 顶部，此处只负责切面配置。
#
# 与 pulse.nix、mygo-music.nix 一致，消费本地包时显式引用 `pkgs.local.disktree`，
# 不使用 `pkgs.disktree`，以明确区分本地包和 nixpkgs 包（当前 nixpkgs 未收录该应用）。
#
# 与 pulse.nix 一致，本切面只安装软件包，不生成配置文件。
# 上次扫描的目录、标记列表和窗口设置存放在应用自身状态文件里
# （${XDG_STATE_HOME:-~/.local/state}/nsh-disktree/state.json），由应用维护，不由 Nix 管理。
#
# 界面使用 GTK4，声音播放依赖 GStreamer。宿主 includes 里的 desktop._.platform._.gstreamer
# 已提供 GStreamer 插件，因此本切面不重复声明 nixos 级配置，只声明 homeManager 类。
_: {
  lossilk.desktop._.apps._.disktree.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.local.disktree
    ];
  };
}
