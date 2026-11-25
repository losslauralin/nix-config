# lossilk.desktop._.umbriel-noctalia-desktop 是 "The Noctalia Family" 桌面路线的 glue 切面。
#
# 本路线同时启用 compositor Umbriel、shell Noctalia 和 Noctalia Greeter 三个独立能力切面,
# 分别对应 compositor._.umbriel、shell._.noctalia 和 greeter._.noctalia-greeter。
# 按 CONTEXT.md §Desktop Route Terms 的分工, 本 glue 只处理三者配对产生的耦合接线:
#   - 配置 Umbriel 通过 general.autostart 启动 Noctalia shell, 并绑定 15 条 Noctalia IPC 键位。
#   - 关闭 catppuccin 对 foot 的静态配色注入, 改由 Noctalia 模板提供终端配色。
# BROWSER、TERMINAL 和 FILE_MANAGER seam 分别由 chrome、foot 和 file-manager 切面通过 lib.getExe 自行导出。
# VM、硬件和磁盘等机器事实留在 host spec 中声明。
{lossilk, ...}: {
  lossilk.desktop._.umbriel-noctalia-desktop = {
    includes = with lossilk; [
      audio
      desktop._.appearance._.fonts
      (desktop._.appearance._.catppuccin "latte" "mauve")
      desktop._.browsers._.chrome
      desktop._.terminals._.foot
      desktop._.platform._.flatpak
      desktop._.input._.fcitx5-rime-wanxiang
      desktop._.compositor._.umbriel
      desktop._.shell._.noctalia
      desktop._.greeter._.noctalia-greeter
    ];

    homeManager = {
      # foot 终端配色改由 desktop/shell/noctalia.nix 中的 terminal-sequences 模板提供，跟随 Noctalia 当前主题及 GUI 覆盖。
      # 关闭 catppuccin 对 foot 的静态配置，避免 latte 浅色静态主题与动态模板冲突。其余 GUI 程序的 catppuccin 主题仍由 autoEnable 管理。
      catppuccin.foot.enable = false;

      programs.umbriel.settings = {
        # 默认模板中 `autostart = []`，不会自动启动 shell，缺少 Noctalia 时屏幕只会显示空白工作区背景。
        general.autostart = ["noctalia"];

        # 绑定 Noctalia shell IPC 键位，上游示例未包含这些映射。
        # 可用面板 id 以 `noctalia msg panel-open <invalid>` 的输出列表为准，包括 clipboard、control-center、launcher、polkit、session、setup-wizard、test、tray-drawer 和 wallpaper。
        keybinds = {
          "Mod+S" = {
            action = "spawn noctalia msg panel-toggle control-center";
            repeat = false;
          };
          "Mod+V" = {
            action = "spawn noctalia msg panel-toggle clipboard";
            repeat = false;
          };
          "Mod+X" = {
            action = "spawn noctalia msg panel-toggle session";
            repeat = false;
          };
          # Mod+O 保留给模板的 column-toggle-tabbed，概览键位改为 Mod+W，沿用提交 35f94b2 的避让约定。
          "Mod+Shift+S" = {
            action = "spawn noctalia msg settings-toggle";
            repeat = false;
          };
          "Mod+Alt+L" = {
            action = "spawn noctalia msg session lock";
            repeat = false;
          };

          # 截图使用 Noctalia 内置选区与标注功能，不额外安装 grim 和 slurp。
          "Print" = {
            action = "spawn noctalia msg screenshot-region";
            repeat = false;
          };
          "Shift+Print" = {
            action = "spawn noctalia msg screenshot-fullscreen";
            repeat = false;
          };

          # 音量、亮度和媒体键通过 Noctalia IPC 触发而非 wpctl、brightnessctl 或 playerctl，因为本机仅安装了 wpctl，且 Noctalia 会同时显示 OSD。
          # 按上游 keybinds 文档建议设置 allow_when_locked，保证锁屏状态下仍可调节音量与亮度。
          "XF86AudioRaiseVolume" = {
            action = "spawn noctalia msg volume-up";
            allow_when_locked = true;
          };
          "XF86AudioLowerVolume" = {
            action = "spawn noctalia msg volume-down";
            allow_when_locked = true;
          };
          "XF86AudioMute" = {
            action = "spawn noctalia msg volume-mute";
            allow_when_locked = true;
          };
          "XF86AudioMicMute" = {
            action = "spawn noctalia msg mic-mute";
            allow_when_locked = true;
          };
          "XF86MonBrightnessUp" = {
            action = "spawn noctalia msg brightness-up";
            allow_when_locked = true;
          };
          "XF86MonBrightnessDown" = {
            action = "spawn noctalia msg brightness-down";
            allow_when_locked = true;
          };
          "XF86AudioPlay" = {
            action = "spawn noctalia msg media toggle";
            repeat = false;
          };
          "XF86AudioNext" = {
            action = "spawn noctalia msg media next";
            repeat = false;
          };
          "XF86AudioPrev" = {
            action = "spawn noctalia msg media previous";
            repeat = false;
          };
        };
      };
    };
  };
}
