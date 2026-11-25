# lossilk.desktop._.shell._.noctalia 提供原生 Wayland 桌面 shell Noctalia。
#
# Noctalia v5 是 "The Noctalia Family" 的首个组件, 使用原生 C++ 实现, 不依赖 Qt 和 GTK。
# 它提供 bar、launcher、control center、notification、lockscreen、wallpaper、OSD、clipboard、
# session panel 和桌面 widget, 支持 niri、hyprland、sway、mango、labwc 和 umbriel 等 compositor。
#
# 本切面与 compositor 解耦, 只声明 shell 自身。启动方式、IPC 键位以及 Noctalia 的窗口和图层规则
# 属于路线级协调, 由 glue 切面 lossilk.desktop._.umbriel-noctalia-desktop 负责。
#
# NixOS 和 Home Manager 两侧都使用原生模块, 不依赖 noctalia flake。
# NixOS 侧启用 programs.noctalia.enable 和 programs.noctalia.recommendedServices。
# recommendedServices 按官方 NixOS 文档补齐 wifi、bluetooth、power-profile 和 battery 所需的依赖,
# 包括 NetworkManager、蓝牙、power-profiles-daemon 和 UPower。这些选项全部使用 mkDefault, 已有配置优先。
# Home Manager 侧使用 programs.noctalia.enable、checkConfig 和 settings。
# settings 生成 ~/.config/noctalia/config.toml。checkConfig 在构建期运行 noctalia config validate 校验 schema。
#
# 本切面不使用 systemd service, 而是由 compositor 的 autostart 启动 shell。
# 这避免了与 compositor session target 的启停时序耦合。官方 Umbriel 指南也采用此方式。
_: {
  lossilk.desktop._.shell._.noctalia = {
    nixos = {
      programs.noctalia = {
        enable = true;
        recommendedServices.enable = true;
      };
    };

    homeManager = {
      config,
      pkgs,
      ...
    }: {
      # foot 和 kitty 等终端支持通过 OSC 序列动态改色，但不支持热重载配置文件。
      # Noctalia 官方方案把原始 ESC 和 BEL 字节连同 {{colors.*}} 占位符直接写入模板文件。
      # shell 渲染占位符后，再通过 post_hook 执行 tee 写入所有终端 pty，使终端配色随当前主题和 GUI 覆盖实时更新。
      # 参考 https://docs.noctalia.dev/noctalia/templates/community/terminal-templates/。
      #
      # 这里在构建期用 printf 生成原始字节文件，不能放一个输出序列的 shell 脚本。
      # 渲染器只替换占位符，post_hook 也只执行 tee 而不执行文件，如果放脚本则会把整段 shell 源码连同 shebang 直接打印到终端且不改色。
      # 这里复刻官方文档中把 printf 输出重定向到模板文件的字节内容。
      xdg.configFile."noctalia/templates/terminal-sequences".source = pkgs.runCommandLocal "noctalia-terminal-sequences" {} ''
        {
          printf '\033]10;{{colors.terminal_foreground.default.hex}}\007'
          printf '\033]11;{{colors.terminal_background.default.hex}}\007'
          printf '\033]4;0;{{colors.terminal_normal_black.default.hex}}\007'
          printf '\033]4;1;{{colors.terminal_normal_red.default.hex}}\007'
          printf '\033]4;2;{{colors.terminal_normal_green.default.hex}}\007'
          printf '\033]4;3;{{colors.terminal_normal_yellow.default.hex}}\007'
          printf '\033]4;4;{{colors.terminal_normal_blue.default.hex}}\007'
          printf '\033]4;5;{{colors.terminal_normal_magenta.default.hex}}\007'
          printf '\033]4;6;{{colors.terminal_normal_cyan.default.hex}}\007'
          printf '\033]4;7;{{colors.terminal_normal_white.default.hex}}\007'
          printf '\033]4;8;{{colors.terminal_bright_black.default.hex}}\007'
          printf '\033]4;9;{{colors.terminal_bright_red.default.hex}}\007'
          printf '\033]4;10;{{colors.terminal_bright_green.default.hex}}\007'
          printf '\033]4;11;{{colors.terminal_bright_yellow.default.hex}}\007'
          printf '\033]4;12;{{colors.terminal_bright_blue.default.hex}}\007'
          printf '\033]4;13;{{colors.terminal_bright_magenta.default.hex}}\007'
          printf '\033]4;14;{{colors.terminal_bright_cyan.default.hex}}\007'
          printf '\033]4;15;{{colors.terminal_bright_white.default.hex}}\007'
          printf '\033]19;{{colors.terminal_selection_fg.default.hex}}\007'
          printf '\033]17;{{colors.terminal_selection_bg.default.hex}}\007'
          printf '\033]12;{{colors.terminal_cursor.default.hex}}\007'
        } > "$out"
      '';

      programs.noctalia = {
        enable = true;
        checkConfig = true;

        settings = {
          shell = {
            lang = "zh-Hans";
            polkit_agent = true; # compositor 不自带 polkit agent, 由 shell 提供认证代理
            clipboard_enabled = true;
          };

          # 与桌面路线中的 catppuccin latte 和 mauve 主题保持一致。
          theme = {
            mode = "light";
            source = "builtin";
            builtin = "Catppuccin";

            # shell 将上方模板中的 {{colors.*}} 占位符渲染到 output_path，再通过 post_hook 把 OSC 序列写入所有终端 pty。
            # 此配置位于 Noctalia 官方 schema 的 theme.templates.user.<name> 下。
            templates.user.terminal-sequences = {
              input_path = "${config.xdg.configHome}/noctalia/templates/terminal-sequences";
              output_path = "${config.xdg.cacheHome}/terminal-sequences";
              post_hook = "tee /dev/pts/[0-9]* < ${config.xdg.cacheHome}/terminal-sequences";
            };
          };

          wallpaper.enabled = true;

          # bar 刻意留空 center lane。
          # 在 src/shell/bar/bar.cpp 的 layoutBarSections 中，start、center 和 end 三个槽位独立定宽且均开启 setClipChildren(true)。
          # center 非空时固定居中，end 槽位可用宽度被锁死为 W_bar/2 - padding - center/2，超出时从左侧裁剪。
          # 在 scale 1.35 且 margin_ends 100 的条件下，clock 与 media 占据中线时 end 只剩 695px，小于其自然宽度 706px，导致 end 首位 tray 的左圆角和半个图标被裁切。
          # media 宽度按 clamp(内容, 80, 220) * scale 计算，有标题时达到上限触发裁剪，未播放时仅 76px 不触发。
          #
          # 将 center 留空后，布局分支改为 end 取自然宽度、start 占剩余宽度，中间留出约 420px 缓冲吸收长标题或 SSID，两边均不裁剪。
          # 因此把 clock 和 media 按从左到右的顺序放在 end 头部。
          #
          # 本配置是 bar 的唯一声明源。在 Settings GUI 中修改 bar 会写入 ~/.local/state/noctalia/settings.toml，该 sidecar 在 config_service 的 deepMerge 中后合并，会覆盖此处声明。
          bar.default = {
            start = ["launcher" "wallpaper" "workspaces" "wallhaven"];
            center = [];
            end = [
              "clock"
              "media"
              "tray"
              "notifications"
              "clipboard"
              "network"
              "bluetooth"
              "volume"
              "brightness"
              "battery"
              "control-center"
              "session"
            ];

            margin_ends = 100; # 浮动 bar，两端各留 100 逻辑像素
            thickness = 40;
            widget_spacing = 5;
            scale = 0.95;
            font_family = "JetBrainsMono Nerd Font";
            font_weight = 400;

            # capsule_thickness 是相对 thickness 的比例，与单个 widget 的 scale 无关。
            capsule = true;
            capsule_thickness = 0.6;
            capsule_opacity = 0.6;
            capsule_border = "tertiary";
            capsule_foreground = "tertiary";
          };
        };
      };
    };
  };
}
