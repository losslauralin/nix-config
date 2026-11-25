# Umbriel 是 Noctalia 系列中的独立 Wayland compositor，基于 wlroots 和 C++23 实现。
# 它提供 scrolling、dwindle 和 master 布局，支持按输出划分工作区，以及模糊、阴影、圆角和动画效果。
#
# 软件包和 NixOS 集成来自上游 flake inputs.umbriel 提供的 nixosModules，包含以下内容:
#   - 安装软件包并配置 services.displayManager.sessionPackages，使 greeter 能够发现会话。
#   - 配置 systemd.packages 和 systemd.user.services.umbriel。
#   - 将 xdg-desktop-portal-umbriel 和 wayland-session 接入 xdg.portal。
#     Umbriel 会在 umbriel.service 中自行启动 XWayland。
#     实测启动命令为 `Xwayland :0 -rootless`，而不是 xwayland-satellite，因此不需要安装 xwayland-satellite。
#   - 通过 disabledModules 禁用 nixpkgs 中的 programs/wayland/umbriel.nix，避免两份模块定义冲突。
#
# 配置加载机制如下，不要改成在这里写全所有配置项的形式。
# Umbriel 按以下顺序查找配置文件，只采用首个存在的文件，不会与包内默认配置合并:
#   1. $XDG_CONFIG_HOME/umbriel/config.toml，由 Home Manager 生成。
#   2. $XDG_CONFIG_DIRS/umbriel/config.toml。
#   3. share/umbriel/config.toml，即包内自带的上游 examples/config.toml。
#
# 只要第 1 项存在，Umbriel 就会完全跳过第 3 项。
# 本模块由 Home Manager 生成第 1 项，再通过 `[include]` 引入同目录下的模板文件:
#
#   [include].files = [ ./umbriel/config.toml ]
#
# 该 config.toml 是上游 examples/config.toml 的本地副本，由本仓库维护，详情见该文件头部说明。
# 保留该文件的结构是为了在升级 umbriel 时方便与上游做一次 diff，而不是直接跟随上游变更。
#
# 根据上游 configuration 文档，配置合并规则如下:
#   - 先应用 include 引入的文件，最后应用主文件。
#   - 表按 key 合并，[[window_rule]] 和 [[layer_rule]] 这类规则列表会累积。
#   - 普通数组和标量会被主文件替换。
#
# 因此本文件只编写必须覆盖的配置项。
# appearance、input、layout、animation、window_rule、layer_rule 和 colors 等其余配置均保留在模板文件中。
#
# 添加新键位前需要了解内建默认表的生效规则。
# config.toml 中 "Defining this table replaces the built-in bind set" 这句注释已经过时。
# src/config/config.cpp 的实际实现如下:
#
#   loaded.keybinds = defaultKeybinds();
#   // readKeybinds() 按 chord 逐条替换
#   erase_if(loaded.keybinds, sameChord(...));
#   loaded.keybinds.push_back(binding);
#
# src/config/keybind_parse.cpp 中 defaultKeybinds() 定义的内建默认表不会被清空，只会被同名 chord 覆盖。
# 因此最终生效的键位是内建默认表、config.toml 和本文件的并集。
# 内建默认表包含一批未在 examples 中列出但默认可用的键位，例如:
#   - Mod+H、Mod+J、Mod+K 和 Mod+L 用于切换焦点。
#   - Mod+Shift+H、Mod+Shift+J、Mod+Shift+K、Mod+Shift+L 以及 Mod+Shift 加方向键用于移动列或窗口。
#   - Mod+Comma 和 Mod+Period 用于并入或移出窗口。
#   - Mod+W 用于切换概览。
#   - Mod+1 到 Mod+9 以及 Mod+KP_1 到 Mod+KP_9 用于切换工作区。
#   - Mod+Shift+1 到 Mod+Shift+9 用于将窗口移至对应工作区。
#   - Mod+Wheel* 用于切换焦点。
# 判断某个 chord 是否空闲时，必须同时检查内建默认表和 examples，只看 examples 会遗漏绑定。
#
# 内建默认表和 examples 都未预设 window-swap-next 和 window-swap-previous。
# 这两个动作已实现但没有默认绑定，因此由本文件补充。
{inputs, ...}: {
  # nixpkgs 中的 Umbriel 固定在旧提交上，且其 programs.umbriel 模块缺少 systemd 和 portal 集成。
  # 因此这里直接引入上游 flake，以获取最新源码和官方 nixosModules，该模块会通过 disabledModules 禁用 nixpkgs 的同名模块。
  # 配置 follows 使上游共用本 flake 的 nixpkgs，避免重复引入并保持与系统其余部分版本一致。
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
      # Umbriel 的 mode 字符串不需要整数末尾的 .0，例如将 240.0 格式化为 "240"，将 59.94 保留为 "59.94"。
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

      # 收集当前宿主与用户已安装包暴露的可执行程序名，供下方 keybinds 断言核对。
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

      # 这条原生 Home Manager 断言校验所有合并后的 `spawn <cmd>` 键位都指向实际存在的可执行文件。
      # 校验范围同时涵盖本切面和桌面 glue 切面，防止跨切面改名或删除软件包后残留失效键位。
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

      # 上游 Home Manager 模块的 config 段受 `lib.mkIf cfg.enable` 控制，不启用就不会生成 config.toml，也不会安装包。
      # NixOS 侧已经安装了同一个软件包，此处启用仅用于使模块的 xdg.configFile 配置生效。
      programs.umbriel.enable = true;

      # 包内默认配置将 `input.cursor.theme` 设为空字符串，传给 wlroots 的主题名为 nullptr。
      # `wlr_xcursor_manager_create(nullptr, size)` 会调用 `wlr_xcursor_theme_load(NULL, size)`，
      # 当 name 为空时将其设为 "default"，随后由 `xcursor_load_theme("default", ...)` 读取 `~/.icons/default/index.theme`。
      # Home Manager 的 `home.pointerCursor` 会生成该文件，并写入 `Inherits=<name>`。
      #
      # phinger-cursors 的 light 和 dark 指的是指针本身的颜色，而不是桌面配色。
      # 本配置使用 Catppuccin latte 浅色桌面，因此选择 dark 变体以获得黑色指针和白色描边。
      # 如果选择 light 变体，白色指针在浅色背景上几乎不可见。
      home.pointerCursor = {
        enable = true;
        name = "phinger-cursors-dark";
        package = pkgs.phinger-cursors;
        size = 32;
        gtk.enable = true;
      };

      programs.umbriel.settings = {
        # 此处引入同目录下的 config.toml 作为模板，它是上游 examples/config.toml 的本地副本，下方配置项会覆盖它。
        # 默认列宽已在模板中删除，具体位置见模板内的 `# local:` 标记。
        # Noctalia 路线的 autostart 与 IPC 键位定义在 desktop/umbriel-noctalia-desktop.nix 的 glue 切面中。
        include.files = [./umbriel/config.toml];

        # 插入外接鼠标时关闭触控板，拔出后自动恢复。
        # 该状态由 libinput 自行管理，不需要额外的 udev 规则或脚本。
        # 虽然触控板属于笔记本硬件，但该配置项是 Umbriel 的通用输入选项，不涉及具体设备路径或设备名，
        # 因此放在 compositor 切面而不是 host spec 中。
        # 该选项只支持原生会话，嵌套会话中没有 libinput 设备，本机通过 greetd 运行原生会话。
        # 其余 `[input.touchpad]` 选项，如 tap 和 natural_scroll 等，继续沿用包内 examples 的默认值。
        input.touchpad.disable_on_external_mouse = true;

        # 显示器参数来自 host spec 中的 den.schema.host.displays。
        # 模板中不包含 output 配置，注释写明 "Outputs are machine-specific"。
        # 如果不覆盖，Umbriel 会自动选择 preferred 模式，即 60Hz 和 scale 1，不符合本机需求。
        output =
          if host.displays == {}
          then {}
          else lib.mapAttrs mkOutput host.displays;

        # 键位表按 chord 合并。本切面只包含 compositor 通用键位和按 seam 条件启用的可选应用键位。
        # Noctalia shell 的 IPC 键位由 desktop/umbriel-noctalia-desktop.nix 注入。
        keybinds =
          {
            # 以下键位沿用本仓库自 niri 时代保留的习惯，只补充内建默认表和 examples 中均未提供的绑定。
            "Mod+C" = "column-center";

            # 概览保持绑定在 Mod+W，标签组保持绑定在 Mod+O。
            # 上游在提交 11c3a82 的模板中对调了这两个键位，示例中改为 Mod+W 绑定 column-toggle-tabbed，Mod+O 绑定 overview-toggle。
            # 本仓库自 niri 时代起一直使用 Mod+W 打开概览，因此不随上游更改。
            # 这两条键位必须同时显式声明，只写一条会导致另一条沿用模板的新定义。
            "Mod+W" = {
              action = "overview-toggle";
              repeat = false;
            };
            "Mod+O" = {
              action = "column-toggle-tabbed";
              repeat = false;
            };

            # 互换全屏和全宽键位。内建默认表与 examples 的默认定义如下:
            #   - Mod+F 绑定 window-toggle-fullscreen，切换全屏显示。
            #   - Mod+Ctrl+F 绑定 window-toggle-maximize，使窗口占满整列宽度。
            # 本仓库将单手可按的 Mod+F 绑定为常用的占满宽度，将全屏移至 Mod+Ctrl+F。
            # 两条键位都必须显式声明，只写一条只会覆盖一个 chord，另一条仍保留内建动作，无法完成互换。
            "Mod+F" = {
              action = "window-toggle-maximize";
              repeat = false;
            };
            "Mod+Ctrl+F" = {
              action = "window-toggle-fullscreen";
              repeat = false;
            };

            # 在布局顺序内交换窗口位置，在 scrolling 布局下用于同一列内换位。
            # 上游未提供该预设绑定，详情见文件开头的内建默认表说明。
            "Mod+Shift+Comma" = {
              action = "window-swap-previous";
              repeat = false;
            };
            "Mod+Shift+Period" = {
              action = "window-swap-next";
              repeat = false;
            };

            # 内建默认表只有 Mod+Escape 一条退出绑定，此处补充 Ctrl+Alt+Delete。
            "Ctrl+Alt+Delete" = {
              action = "session-quit";
              repeat = false;
            };
          }
          # 以下为可选应用 seam 键位，仅在宿主启用了对应切面时绑定，避免产生失效键位。
          // lib.optionalAttrs (config.home.sessionVariables ? TERMINAL) {
            # 模板中默认绑定 kitty，本配置改由 foot 等终端切面导出 TERMINAL seam。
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
            # 上游将 Mod+P 绑定为 window-toggle-pinned，因此文件管理器改绑到 Mod+E。
            "Mod+E" = {
              action = "spawn ${config.home.sessionVariables.FILE_MANAGER}";
              repeat = false;
            };
          }
          // lib.optionalAttrs (config.xdg.desktopEntries ? eta) {
            # 启动 eta PWA 的 agent 应用。Mod+A 在上游内建默认表和模板中均未占用。
            # 启动命令来自 modules/ai/eta/pwa.nix 中的 xdg.desktopEntries.eta.exec，未启用 eta PWA 切面的宿主不绑定此键。
            "Mod+A" = {
              action = "spawn ${config.xdg.desktopEntries.eta.exec}";
              repeat = false;
            };
          };
      };
    };
  };
}
