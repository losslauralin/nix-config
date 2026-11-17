# lossilk.desktop._.shell._.noctalia —— Noctalia shell capability (native Wayland).
#
# "The Noctalia Family" 第一件: 原生 C++ Wayland shell (无 Qt/GTK), v5。
# 接管 bar / launcher / control center / notification / lockscreen / wallpaper /
# OSD / clipboard / session panel / 桌面 widget。支持 niri / hyprland / sway /
# mango / labwc / umbriel 等多种 compositor。
#
# 与 compositor 解耦: 本切面只声明 shell 自身。启动方式、IPC 键位、
# Noctalia 窗口/图层规则等对接细节属于路线级协调, 由 glue aspect 负责
# (见 lossilk.desktop._.umbriel-noctalia-desktop)。
#
# 两侧都是原生模块, 不依赖 noctalia flake:
#   - NixOS: `programs.noctalia.{enable,recommendedServices}`
#     recommendedServices 按官方 NixOS 文档补齐 shell 的 wifi / bluetooth /
#     power-profile / battery 依赖 (NetworkManager、蓝牙、power-profiles-daemon、
#     UPower), 全部 mkDefault, 已有配置优先。
#   - HM: `programs.noctalia.{enable,checkConfig,settings}`; settings 生成
#     `~/.config/noctalia/config.toml`, checkConfig 在构建期跑
#     `noctalia config validate` 校验 schema。
#
# 不走 systemd service: shell 由 compositor 的 autostart 拉起, 避免和
# compositor session target 的启停时序耦合 (官方 Umbriel 指南也是这个做法)。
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
      # foot / kitty 等终端支持 OSC 序列改色, 但不支持热重载配置。
      # Noctalia 的官方做法: 模板文件本身就是 OSC 序列 (ESC/BEL 原始字节 +
      # {{colors.*}} 占位符); shell 渲染占位符, 再用 post_hook
      # (tee /dev/pts/*) 把文件内容打进所有终端 pty → 终端颜色跟随 Noctalia
      # 当前主题 (含 GUI 覆盖), 无需终端侧静态配色, 也不用 monkey patch。
      # 见 https://docs.noctalia.dev/noctalia/templates/community/terminal-templates/
      #
      # 这里用构建期 printf 生成它, 而不是写一个 "打印这些序列的脚本":
      # 渲染只替换占位符, post_hook 只 tee 文件、不执行它, 所以脚本形态会被
      # 原样打进终端 —— 每次换主题时 foot 里出现的就是那几十行 shell 源码
      # (连 #! 行一起), 颜色不变, 重开终端才干净。官方文档的模板生成脚本正是
      # 把 printf 的输出重定向进文件, 这里复刻同一份字节。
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

          # 跟路线里的 catppuccin latte/mauve 主题保持一致
          theme = {
            mode = "light";
            source = "builtin";
            builtin = "Catppuccin";

            # 终端配色模板: shell 渲染上方脚本的 {{colors.*}} 占位符到
            # output_path, 再用 post_hook 把 OSC 序列广播给所有终端 pty。
            # 放在 theme.templates.user.<name> (Noctalia 官方 schema, 非补丁)。
            templates.user.terminal-sequences = {
              input_path = "${config.xdg.configHome}/noctalia/templates/terminal-sequences";
              output_path = "${config.xdg.cacheHome}/terminal-sequences";
              post_hook = "tee /dev/pts/[0-9]* < ${config.xdg.cacheHome}/terminal-sequences";
            };
          };

          wallpaper.enabled = true;

          # bar 布局: 故意不留 center lane。
          #
          # 三个 lane 各自定宽、互不让位 (src/shell/bar/bar.cpp layoutBarSections):
          # start 左对齐, center 钉在 bar 中线, end 占中线之后剩下的那块, 每个槽
          # setClipChildren(true), 溢出的一方被裁 —— end 段从**左边**裁, 因为它是
          # 右对齐到槽尾的。center 一非空, end 能拿到的宽度就是定值:
          #   W_bar/2 - padding - center/2
          # 实测 (scale 1.35, margin_ends 100) clock+media 占中线时 end 只剩 695,
          # 而 end 的自然宽度 ~706: 差 11px, 被切掉的正好是 end 列表第一个 tray 的
          # 左圆角 + 半个图标, 贴在 media 胶囊右边界上, 看起来像两颗胶囊重叠。
          # 触发条件是 media 的宽度: clamp(内容, 80, max_length 220) * scale, 顶到上限
          # 才够宽 (有标题时), 没播放时只有 76, 所以表现成"有时好有时坏"。
          #
          # center 留空走另一条分支: end 直接拿自然宽度、start 拿剩下的, 两边都不裁;
          # 中间空出的 ~420px 变成 dead zone, 吸收标题 / SSID 这类变长标签的增长。
          # 代价是 clock/media 不再居中, 整簇贴在右端 —— 这也就是 clock、media 排到
          # end 头部的原因 (顺序即从左到右)。
          #
          # 这份是唯一真源: Settings GUI 改 bar 会把 [bar.default] 写回
          # ~/.local/state/noctalia/settings.toml, 而那个 sidecar 在 config_service
          # 里是后合并的 (deepMerge), 会盖掉这里的值。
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

            margin_ends = 100; # 浮动 bar, 两端各留 100 逻辑像素
            thickness = 40;
            widget_spacing = 5;
            scale = 0.95;
            font_family = "JetBrainsMono Nerd Font";
            font_weight = 400;

            # 胶囊: capsule_thickness 是相对 thickness 的比例, 与 per-widget scale 无关。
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
