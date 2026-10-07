# lossilk.desktop._.apps._.file-manager —— GUI 文件管理器 (Nautilus)。
#
# Nautilus 是 GTK4/libadwaita + Wayland 原生, 与本机的 Umbriel + Noctalia +
# gtk portal 同栈。(Dolphin 会拉进整套 KDE Frameworks; Thunar/Nemo 是 GTK3,
# 缩略图/归档还要额外插件。)
#
# 移动盘挂载不在本切面: 那是 host 事实, 由 host spec 的 services.udisks2 提供。
#
# `FILE_MANAGER` 由本切面导出, 供 desktop/compositor/umbriel.nix 的 `Mod+E` 消费。
_: {
  lossilk.desktop._.apps._.file-manager = {
    # gvfs 提供 `trash://` 和网络位置的 GIO 模块; 缺它时回收站报"不支持该操作"。
    nixos = _: {
      services.gvfs.enable = true;
    };

    homeManager = {
      pkgs,
      lib,
      ...
    }: {
      home.packages = [
        pkgs.nautilus
      ];

      # mkDefault: 别的 host 想换文件管理器时可在自己的 include 里覆盖。
      home.sessionVariables.FILE_MANAGER = lib.mkDefault "nautilus";

      # 不设 xdg.mimeApps: `~/.config/mimeapps.list` 是运行时状态, GTK 应用会
      # 自己重写它, HM 接管后激活会以 "Existing file would be clobbered" 失败。
      # 代价: `inode/directory` 默认关联要在 GUI 里点一次"设为默认文件管理器"。
    };
  };
}
