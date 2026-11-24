# lossilk.desktop._.compositor._.umbriel —— Umbriel compositor capability.
#
# "The Noctalia Family" 第二件: 独立 Wayland compositor (wlroots/C++23):
# scrolling / dwindle / master 布局, per-output workspace, blur / shadow / 圆角 / 动画.
#
# 包与 NixOS 接线来自上游 flake 的 nixosModules (inputs.umbriel):
#   - 装包 + services.displayManager.sessionPackages (greeter 才能发现 session)
#   - systemd.packages / systemd.user.services.umbriel
#   - xdg.portal 接入 xdg-desktop-portal-umbriel + wayland-session 基座
#     XWayland 由 Umbriel 自己在 umbriel.service 里拉起 (实测是普通 `Xwayland :0 -rootless`,
#     不是 xwayland-satellite), 所以不需要装 satellite。
#   - 它会 disabledModules 掉 nixpkgs 的 programs/wayland/umbriel.nix, 避免两份定义冲突
#
# ---------------------------------------------------------------------------
# 配置机制 (关键, 别改成"写全"的形式)
# ---------------------------------------------------------------------------
# Umbriel 按顺序查找 "首个存在的文件生效", 不会与包内那份合并:
#   1. $XDG_CONFIG_HOME/umbriel/config.toml   ← HM 生成的那份
#   2. $XDG_CONFIG_DIRS/umbriel/config.toml
#   3. share/umbriel/config.toml              ← 包内, = 上游 examples/config.toml
#
# 所以只要 (1) 存在, (3) 就被整块跳过。这里 (1) 由 HM 生成, 它再用 `[include]`
# 把本切面旁边那份模板拉进来:
#
#   [include].files = [ ./umbriel/config.toml ]
#
# config.toml 是上游 examples/config.toml 的副本, 归本仓库所有 (见该文件头)。
# 保持它的形状是为了 bump umbriel 时能跟上游 diff 一次, 不是跟随上游。
#
# 合并语义 (上游 configuration 文档):
#   - include 的文件先应用, 主文件最后应用
#   - 表按 key 合并; [[window_rule]] / [[layer_rule]] 之类规则列表**累积**
#   - 普通数组和标量**被主文件替换**
#
# 因此这里只写必须覆盖的几项, 其余 (appearance / input / layout / animation /
# window_rule / layer_rule / colors …) 都在那份模板里。
#
# ---------------------------------------------------------------------------
# 键位与「内建默认表」(加键前必读)
# ---------------------------------------------------------------------------
# config.toml 里那句 "Defining this table replaces the built-in bind set"
# 是过时的注释。实际实现 (src/config/config.cpp):
#
#   loaded.keybinds = defaultKeybinds();          // 先装内建表
#   ...readKeybinds() 里按 chord 逐条:            // 再按 chord 覆盖
#     erase_if(loaded.keybinds, sameChord(...));
#     loaded.keybinds.push_back(binding);
#
# 内建表 (src/config/keybind_parse.cpp: defaultKeybinds()) 从不被清空, 只被
# **同名 chord** 顶掉。所以真正生效的键位 = 内建表 ∪ config.toml ∪ 本文件。
# 内建表里有 examples 没列出、但一直能用的一批, 例如:
#   Mod+H/J/K/L 焦点 · Mod+Shift+H/J/K/L 移动列/窗口 · Mod+Shift+方向
#   Mod+Comma/Period 吞并 · Mod+W 概览 · Mod+1..9 与 Mod+KP_1..9 工作区
#   Mod+Shift+1..9 移动 · Mod+Wheel* 焦点
# 判断某个 chord 是否空闲时, 必须两者都查, 只看 examples 会漏。
#
# 内建/examples 都没有 preset 的常用动作: window-swap-next / -previous
# (action 存在但没绑), 由本文件补上。
{inputs, ...}: {
  # Umbriel compositor。nixpkgs 里的版本钉在旧 commit 上 (且 nixpkgs 的
  # programs.umbriel 模块缺 systemd/portal 接线), 所以直接引上游 flake:
  # 拿到最新源码 + 官方 nixosModules (会 disabledModules 掉 nixpkgs 的同名模块)。
  # follows 让上游共用本 flake 的 nixpkgs —— 只保留一份, 且与系统其余部分一致。
  flake-file.inputs.umbriel = {
    url = "github:noctalia-dev/umbriel";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.desktop._.compositor._.umbriel = {
    nixos = {...}: {
      imports = [inputs.umbriel.nixosModules.default];

      programs.umbriel.enable = true;
    };

    homeManager = {
      lib,
      config,
      osConfig ? {},
      pkgs,
      host,
      ...
    }: let
      # 240.0 -> "240" (Umbriel mode 串不需要小数尾巴), 59.94 -> "59.94"
      fmtRefresh = value: lib.removeSuffix ".0" (builtins.toJSON value);

      mkOutput = _: display: {
        enabled = true;
        mode = "${toString display.width}x${toString display.height}@${fmtRefresh display.refresh}";
        position = [display.x display.y];
        scale = display.scaling;
        vrr =
          if display.vrr == false
          then "disabled"
          else if display.vrr == "on-demand"
          then "fullscreen"
          else "always";
      };

      # 收集当前宿主与用户已安装包暴露的可执行程序名, 供下方 keybinds 断言核对。
      allPkgs = (osConfig.environment.systemPackages or []) ++ config.home.packages;
      installedPrograms = lib.unique (
        lib.concatLists (
          map (
            p:
              (lib.optional (p ? meta && p.meta ? mainProgram) p.meta.mainProgram)
              ++ (lib.optional (p ? pname) p.pname)
          )
          allPkgs
        )
      );

      profileBinPrefix = "${config.home.profileDirectory}/bin/";
      spawnCommandOf = binding: let
        act =
          if builtins.isAttrs binding
          then binding.action or ""
          else binding;
      in
        if lib.hasPrefix "spawn " act
        then builtins.head (lib.splitString " " (lib.removePrefix "spawn " act))
        else null;

      spawnTargetExists = cmd:
        if lib.hasPrefix "/nix/store/" cmd
        then true
        else if lib.hasPrefix profileBinPrefix cmd
        then builtins.elem (lib.removePrefix profileBinPrefix cmd) installedPrograms
        else builtins.elem cmd installedPrograms;

      brokenSpawnKeybinds = lib.filterAttrs (
        _: binding: let
          cmd = spawnCommandOf binding;
        in
          cmd != null && !(spawnTargetExists cmd)
      ) (config.programs.umbriel.settings.keybinds or {});
    in {
      imports = [inputs.umbriel.homeModules.default];

      # 原生 HM 断言: 校验所有合并后的 `spawn <cmd>` 键位指向真实存在的可执行文件
      # (无论是来自本切面还是桌面 glue 切面), 防止跨切面改名或删包后留下死键。
      assertions = [
        {
          assertion = brokenSpawnKeybinds == {};
          message = "programs.umbriel.settings.keybinds 包含找不到的 spawn 命令: ${
            lib.concatStringsSep ", " (
              lib.mapAttrsToList (chord: b: "${chord} -> ${spawnCommandOf b}") brokenSpawnKeybinds
            )
          }";
        }
      ];

      # 上游 HM 模块的 config 段是 `lib.mkIf cfg.enable` —— 不打开就不会
      # 生成 config.toml, 也不会装包。NixOS 侧已经装过同一个包, 这里只是
      # 让模块的 xdg.configFile 接线生效。
      programs.umbriel.enable = true;

      # 光标。包内默认 `input.cursor.theme = ""` 传给 wlroots 的是 nullptr:
      #   wlr_xcursor_manager_create(nullptr, size)
      #   → wlr_xcursor_theme_load(NULL, size) 里 `if (!name) name = "default";`
      #   → xcursor_load_theme("default", ...) 读 ~/.icons/default/index.theme
      # HM 的 home.pointerCursor 正好生成那个文件 (内容 Inherits=<name>)。
      #
      # phinger-cursors 的 light/dark 说的是**指针自己**的颜色, 不是桌面配色:
      # 本路线是 Catppuccin latte 浅色桌面, 所以取 dark (黑指针 + 白描边),
      # 取 light 会得到白指针, 在浅背景上基本看不见。
      home.pointerCursor = {
        enable = true;
        name = "phinger-cursors-dark";
        package = pkgs.phinger-cursors;
        size = 32;
        gtk.enable = true;
      };

      programs.umbriel.settings = {
        # 模板: 本切面旁边的 config.toml (上游 examples/config.toml 的副本)。
        # 下面各项覆盖它。列宽默认已在模板里删掉, 见该文件的 `# local:` 处。
        # Noctalia 路线的 autostart 与 IPC 键位归属 glue 切面 (desktop/umbriel-noctalia-desktop.nix)。
        include.files = [./umbriel/config.toml];

        # 插入外接鼠标后关掉触控板, 拔掉自动恢复 (libinput 自己管这个状态, 不需要
        # 额外 udev 规则或脚本)。触控板是笔记本硬件, 但键名是 Umbriel 的通用输入选项
        # 而非机器事实 (无路径/设备名), 所以写在 compositor 切面而不是 host spec。
        # 只支持原生会话 (嵌套会话里没有 libinput 设备), 本机是 greetd 原生会话。
        # 其余 [input.touchpad] 项 (tap / natural_scroll / ...) 继续保持包内
        # examples 的默认, 这里不碰。
        input.touchpad.disable_on_external_mouse = true;

        # 显示器事实来自 host spec (den.schema.host.displays)。
        # 模板里不写 output ("Outputs are machine-specific"), 不覆盖的话
        # Umbriel 自动选 preferred 模式 —— 那是 60Hz + scale 1, 不是本机要的。
        output =
          if host.displays == {}
          then {}
          else lib.mapAttrs mkOutput host.displays;

        # 表按 chord 合并。本切面只放 compositor 通用键位与按 seam 门控的可选应用键位;
        # Noctalia shell 的 IPC 键位由 desktop/umbriel-noctalia-desktop.nix 注入。
        keybinds =
          {
            # --- 仓库惯例 (沿用 niri 时代的键位; 只补内建/examples 都没有的) ------
            "Mod+C" = "column-center";

            # 概览留在 Mod+W、tab 组留在 Mod+O。上游在模板 11c3a82 这一版把这两条
            # 对调了 (示例现在 Mod+W=column-toggle-tabbed, Mod+O=overview-toggle),
            # 而本仓库的 Mod+W=概览是从 niri 时代沿用下来的手位, 不跟着换。
            # 两条都显式写: 只写一条的话另一条就跟着模板漂了。
            "Mod+W" = {
              action = "overview-toggle";
              repeat = false;
            };
            "Mod+O" = {
              action = "column-toggle-tabbed";
              repeat = false;
            };

            # 全屏 / 全宽 互换。内建表与 examples 都是:
            #   Mod+F       = window-toggle-fullscreen (真·全屏)
            #   Mod+Ctrl+F  = window-toggle-maximize   (占满整列宽度)
            # 本仓库想要反过来: 单手 Mod+F 走常用的「占满宽度」, 全屏挪到
            # Mod+Ctrl+F。两条都要显式写 —— 只写一条只会顶掉一个 chord,
            # 另一条仍是内建的那个动作, 交换就只做了一半。
            "Mod+F" = {
              action = "window-toggle-maximize";
              repeat = false;
            };
            "Mod+Ctrl+F" = {
              action = "window-toggle-fullscreen";
              repeat = false;
            };

            # 交换窗口 (layout order 内的 swap; scrolling 布局下是同一列内换位)。
            # 上游没 preset —— 见文件头「内建默认表」一节。
            "Mod+Shift+Comma" = {
              action = "window-swap-previous";
              repeat = false;
            };
            "Mod+Shift+Period" = {
              action = "window-swap-next";
              repeat = false;
            };

            # 退出。内建只有 Mod+Escape 一条, 这里补回 Ctrl+Alt+Delete。
            "Ctrl+Alt+Delete" = {
              action = "session-quit";
              repeat = false;
            };
          }
          # --- 可选应用 seam 键位 (宿主装了对应切面才绑键, 缺省不留死键) ------------
          // lib.optionalAttrs (config.home.sessionVariables ? TERMINAL) {
            # 模板里绑的是 kitty; 终端切面 (如 foot) 导出 TERMINAL seam。
            "Mod+Return" = {
              action = "spawn ${config.home.sessionVariables.TERMINAL}";
              repeat = false;
            };
          }
          // lib.optionalAttrs (config.home.sessionVariables ? BROWSER) {
            "Mod+B" = {
              action = "spawn ${config.home.sessionVariables.BROWSER}";
              repeat = false;
            };
          }
          // lib.optionalAttrs (config.home.sessionVariables ? FILE_MANAGER) {
            # 上游 Mod+P 是 window-toggle-pinned, 所以文件管理器换到 Mod+E。
            "Mod+E" = {
              action = "spawn ${config.home.sessionVariables.FILE_MANAGER}";
              repeat = false;
            };
          }
          // lib.optionalAttrs (config.xdg.desktopEntries ? eta) {
            # 唤醒 agent 应用 (eta PWA)。Mod+A 在上游内建表与模板均为空;
            # 真源是 modules/ai/eta/pwa.nix 的 xdg.desktopEntries.eta.exec,
            # 未挂 eta PWA 切面的宿主不绑此键。
            "Mod+A" = {
              action = "spawn ${config.xdg.desktopEntries.eta.exec}";
              repeat = false;
            };
          };
      };
    };
  };
}
