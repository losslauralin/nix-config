# lossilk.desktop._.apps._.file-manager —— GUI 文件管理器 (luciole)。
#
# luciole 是 Wayland 原生的文件管理器 (libwayland + EGL/OpenGL ES, C++/meson):
# 预览 / 标签页 / 分栏 / Miller 列都是自绘, 不带 GTK 或 Qt 控件库依赖, 也不依赖
# Noctalia shell 或 Umbriel。换掉原先的 Nautilus (GTK4/libadwaita) 是因为同一条
# 路线上它更重, 而 luciole 与本机 compositor 栈直接对齐。
#
# 移动盘挂载不在本切面: 那是 host 事实, 由 host spec 的 services.udisks2 提供。
#
# `FILE_MANAGER` 由本切面导出, 供 desktop/compositor/umbriel.nix 的 `Mod+E` 消费。
# 消费侧只做 `spawn $FILE_MANAGER`, 值是一条可执行文件路径 (见下面 homeManager 半边):
# luciole 不带参数启动就打开 Home (见 `luciole --help`), 不需要 `%U` 之类的占位符。
{inputs, ...}: {
  # luciole 不在 nixpkgs (2026-11 核过 nixos-unstable 与本机 pin), 上游自带 flake。
  #
  # 钉 `cachix` 分支而不是 `main`: 上游 docs/user/installation.md 的 "Binary
  # cache" 一节说跟 main 可能拉到 CI 还没缓存的 commit, 而 cachix 分支永远指向
  # 最后一个已缓存的 commit。
  #
  # 这里也**故意不写** `inputs.nixpkgs.follows`: 覆盖它的任何一个 input 都会改变
  # 派生哈希、造成缓存不命中, 于是只能本地编 C++/meson 整套。两种 miss 是同一件
  # 事的两面 (follows 改哈希, main 拉未缓存的 commit), 都会让 modules/nix/default.nix
  # 里那个 noctalia substituter 白挂。代价: lock 里多一个 luciole 自己的 nixpkgs 节点。
  flake-file.inputs.luciole.url = "github:noctalia-dev/luciole/cachix";

  lossilk.desktop._.apps._.file-manager = {
    # 走官方 NixOS 模块: 它把包系统级装好, 包里带 desktop entry 与
    # xdg-desktop-portal 后端。官方模块只有 package/enable 两个选项, 与本仓库的
    # 切面形态不冲突, 所以不必退回 overlay + 自己装包。
    nixos = {
      config,
      lib,
      ...
    }: {
      imports = [inputs.luciole.nixosModules.default];

      programs.luciole.enable = true;

      # 原生 NixOS 断言: Umbriel 会话下 luciole 必须同时在 extraPortals 与 FileChooser 偏好中生效。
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

      # 文件选择器: 后端进 extraPortals 才算注册, 但注册不等于被选中 —— 选谁由会话的
      # portals.conf 决定, 上游 installation.md 明写 "Luciole's modules do not select the
      # file picker automatically"。
      # 本机 umbriel 会话生效的是 /etc/xdg/xdg-desktop-portal/umbriel-portals.conf, 由
      # inputs.umbriel 的 nixos 模块写 (只有 default=umbriel;gtk); umbriel 包自带的
      # share/xdg-desktop-portal/umbriel-portals.conf 里那行 FileChooser=luciole;gtk 被它
      # 整块盖掉 —— /etc/xdg 优先级更高, 桌面专属文件只取首个存在的、不与包内那份合并
      # (同一机制见 compositor/umbriel.nix 顶部的 config.toml 说明)。所以这里补上那一个
      # 键, 跟 umbriel 模块写的 attrset 合并进同一个文件, 而不是另写一份 config。
      # luciole 排首位、gtk 兜底: luciole 缺失或起不来时对话框仍然有。
      # 取 config.programs.luciole.package 而不是 flake 里那个默认包: 注册的后端要与
      # 实际装的包同源, 有人覆盖 programs.luciole.package 时两者不会分叉。
      # 注意: xdg.portal 会把 extraPortals 也塞进 systemPackages, 所以 luciole 在
      # 那里面出现两次 —— 两份是同一条 store path, buildEnv 折叠, 不是重复安装。
      xdg.portal.extraPortals = [config.programs.luciole.package];
      xdg.portal.config.umbriel."org.freedesktop.impl.portal.FileChooser" = ["luciole" "gtk"];

      # gvfs 提供 `trash://` 和网络位置的 GIO 模块; 缺它时回收站报"不支持该操作",
      # 远程目录也列不出来 —— luciole 走的就是 GIO, 官方文档也要求单独开它。
      services.gvfs.enable = true;
    };

    # 包由上面的 nixos 半边系统级安装, homeManager 只导出 seam。
    homeManager = {
      lib,
      osConfig,
      ...
    }: {
      # 值是绝对路径而不是裸命令名 (BROWSER/TERMINAL 那种): 消费侧只做 spawn, 不靠
      # PATH 更稳, 且跟着 programs.luciole.package 走 —— 上游改二进制名也不用动这里。
      # mkDefault: 别的 host 想换文件管理器时可在自己的 include 里覆盖。
      home.sessionVariables.FILE_MANAGER = lib.mkDefault (lib.getExe osConfig.programs.luciole.package);

      # 不设 xdg.mimeApps: `~/.config/mimeapps.list` 是运行时状态, 文件管理器自己
      # 也会重写它, HM 接管后激活会以 "Existing file would be clobbered" 失败。
      # 代价: `inode/directory` 默认关联要在 GUI 里点一次"设为默认文件管理器"
      # (官方文档也说明安装本身不会把 luciole 设成默认文件管理器)。
    };
  };
}
