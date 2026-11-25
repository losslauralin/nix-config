# lossilk.desktop._.apps._.file-manager 配置 luciole 作为 GUI 文件管理器。
#
# luciole 是基于 libwayland、EGL 和 OpenGL ES 的 Wayland 原生文件管理器，使用 C++ 和 meson 构建。
# luciole 自行绘制预览、标签页、分栏和 Miller 列，不依赖 GTK、Qt、Noctalia shell 或 Umbriel。
# 本仓库使用 luciole 替代原先基于 GTK4 和 libadwaita 的 Nautilus，减少图形库依赖。
#
# 移动盘挂载属于主机配置，由主机规格中的 services.udisks2 提供，不在此切面配置。
#
# 本切面导出 FILE_MANAGER 环境变量，供 desktop/compositor/umbriel.nix 的 Mod+E 快捷键调用。
# 调用侧只执行 `spawn $FILE_MANAGER`，因此下方的 homeManager 配置将该变量设为可执行文件路径。
# 根据 `luciole --help`，无参数启动 luciole 会直接打开用户主目录，不需要 `%U` 等占位符。
{inputs, ...}: {
  # 2026 年 11 月检查 nixos-unstable 和本机锁定版本时，nixpkgs 未收录 luciole，因此直接使用上游 flake。
  #
  # 本配置跟踪 cachix 分支而非 main 分支。
  # 上游 docs/user/installation.md 的 "Binary cache" 一节说明，跟踪 main 可能获取到 CI 尚未缓存的提交，而 cachix 分支始终指向最新已缓存的提交。
  #
  # 此处不设置 `inputs.nixpkgs.follows`。
  # 覆盖上游的任意 input 都会改变 derivation 哈希，导致缓存未命中，系统只能在本地编译 C++ 和 meson 源码。
  # 跟踪 main 或设置 follows 都会使 modules/nix/default.nix 中的 noctalia substituter 无法命中。
  # 这一选择的代价是 flake.lock 中会保留 luciole 自己的 nixpkgs 节点。
  flake-file.inputs.luciole.url = "github:noctalia-dev/luciole/cachix";

  lossilk.desktop._.apps._.file-manager = {
    # 本切面使用官方 NixOS 模块进行系统级安装，该软件包内置了 desktop entry 和 xdg-desktop-portal 后端。
    # 官方模块只提供 package 和 enable 两个选项，与本仓库的切面结构兼容，因此无需通过 overlay 手动安装包。
    nixos = {
      config,
      lib,
      ...
    }: {
      imports = [inputs.luciole.nixosModules.default];

      programs.luciole.enable = true;

      # 以下原生 NixOS 断言确保 Umbriel 会话下 luciole 同时注册在 extraPortals 和 FileChooser 偏好中。
      assertions = [
        {
          assertion = builtins.elem config.programs.luciole.package config.xdg.portal.extraPortals;
          message = "lossilk.desktop._.apps._.file-manager: programs.luciole.package 必须注册在 xdg.portal.extraPortals 中";
        }
        {
          assertion = let
            pref = config.xdg.portal.config.umbriel."org.freedesktop.impl.portal.FileChooser" or "";
            prefList =
              if builtins.isList pref
              then pref
              else lib.splitString ";" pref;
          in
            !(config.programs.umbriel.enable or false) || builtins.elem "luciole" prefList;
          message = "lossilk.desktop._.apps._.file-manager: umbriel 会话启用时 FileChooser 偏好必须包含 luciole";
        }
      ];

      # 将后端加入 extraPortals 仅完成注册，具体由哪个后端提供文件选择器取决于会话的 portals.conf。
      # 上游 installation.md 明确说明 "Luciole's modules do not select the file picker automatically"。
      # 本机 umbriel 会话读取 /etc/xdg/xdg-desktop-portal/umbriel-portals.conf，该文件由 inputs.umbriel 的 NixOS 模块生成，其中只包含 `default=umbriel;gtk`。
      # /etc/xdg 的优先级高于软件包内置目录，桌面专属配置只读取首个存在的文件，不会与包内文件合并。
      # 因此该文件完全覆盖了 umbriel 包内置 share/xdg-desktop-portal/umbriel-portals.conf 中的 `FileChooser=luciole;gtk`。
      # 相同的覆盖机制见 compositor/umbriel.nix 顶部的 config.toml 说明。
      # 因此此处补全 FileChooser 键，与 umbriel 模块生成的属性集合并到同一个配置文件中，而不是创建新文件。
      # 偏好列表中 luciole 排在首位，gtk 作为后备，以便在 luciole 缺失或启动失败时仍能打开对话框。
      # extraPortals 引用 config.programs.luciole.package 而非 flake 默认包，确保在覆盖 programs.luciole.package 时后端与已安装包保持一致。
      # xdg.portal 会将 extraPortals 中的包自动加入 environment.systemPackages，导致 luciole 出现两次。
      # 这两项指向同一个 store path，buildEnv 会自动合并去重，不会造成重复安装。
      xdg.portal.extraPortals = [config.programs.luciole.package];
      xdg.portal.config.umbriel."org.freedesktop.impl.portal.FileChooser" = ["luciole" "gtk"];

      # gvfs 为 GIO 提供 `trash://` 和网络位置支持。
      # 缺少 gvfs 时，回收站会报错 "不支持该操作"，且无法列出远程目录。
      # luciole 依赖 GIO，官方文档要求单独启用 services.gvfs。
      services.gvfs.enable = true;
    };

    # 软件包已在 nixos 模块中完成系统级安装，homeManager 模块仅导出环境变量。
    homeManager = {
      lib,
      osConfig,
      ...
    }: {
      # 此处写入可执行文件的绝对路径，而不是像 BROWSER 或 TERMINAL 那样使用裸命令名。
      # 调用侧直接执行 spawn，使用绝对路径不依赖 PATH 查找，且通过 lib.getExe 自动读取 programs.luciole.package 的二进制名称。
      # 使用 lib.mkDefault 允许其他主机在各自的 include 中覆盖默认文件管理器。
      home.sessionVariables.FILE_MANAGER = lib.mkDefault (lib.getExe osConfig.programs.luciole.package);

      # 此处不配置 xdg.mimeApps，因为 `~/.config/mimeapps.list` 属于运行时状态文件，文件管理器自身会重写它。
      # 由 Home Manager 管理该文件会导致激活时报错 "Existing file would be clobbered"。
      # 因此需要在界面中手动点击一次 "设为默认文件管理器" 来关联 `inode/directory`。
      # 官方文档也说明，仅安装软件包不会自动将 luciole 设为默认文件管理器。
    };
  };
}
