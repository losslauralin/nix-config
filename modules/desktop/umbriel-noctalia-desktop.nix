# lossilk.desktop._.umbriel-noctalia-desktop —— "The Noctalia Family" 桌面路线 glue。
#
# Umbriel (compositor) + Noctalia (shell) + Noctalia Greeter 三件一起跑。
# 三件各自是独立能力切面 (compositor._.umbriel / shell._.noctalia / greeter._.noctalia-greeter)。
# 本 glue 只负责三者配对产生的耦合接线 (CONTEXT.md §Desktop Route Terms):
#   - Umbriel 启动 Noctalia shell (general.autostart) 与 15 条 Noctalia IPC 键位
#   - 关闭 catppuccin 对 foot 的静态注入, 改由 Noctalia 模板驱动终端配色
# BROWSER / TERMINAL / FILE_MANAGER seam 分别由 chrome / foot / file-manager 切面以 lib.getExe 自导出。
# VM / 硬件 / 磁盘事实留在 host spec。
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
      # 终端 (foot) 的配色改由 Noctalia 的 terminal-sequences 模板提供 (见
      # desktop/shell/noctalia.nix): 颜色跟随 Noctalia 当前主题 (含 GUI 覆盖)。
      # 关闭 catppuccin 对 foot 的静态注入, 否则 latte 的浅色会与模板打架, 且终端
      # 配色会有两个来源。其余 GUI 程序的 catppuccin 主题不受影响 (autoEnable 仍在)。
      catppuccin.foot.enable = false;

      programs.umbriel.settings = {
        # 模板里的 `autostart = []`, 不会拉起 shell —— 没有 Noctalia
        # 就没有 bar / 壁纸 / launcher, 屏幕上只有空 workspace 的背景色。
        general.autostart = ["noctalia"];

        # --- Noctalia shell IPC (上游 examples 一条都没绑) --------------------
        # 面板 id 以 `noctalia msg panel-open <错 id>` 的报错列表为准:
        # clipboard, control-center, launcher, polkit, session, setup-wizard,
        # test, tray-drawer, wallpaper.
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
          # Mod+O 保持模板的 column-toggle-tabbed (建/拆 tab 组); 概览改到 Mod+W,
          # niri 时代专门给 shell 留的键 (见 35f94b2 里的避让注释)。
          "Mod+Shift+S" = {
            action = "spawn noctalia msg settings-toggle";
            repeat = false;
          };
          "Mod+Alt+L" = {
            action = "spawn noctalia msg session lock";
            repeat = false;
          };

          # 截图走 Noctalia (自带选区/标注), 不装 grim/slurp。
          "Print" = {
            action = "spawn noctalia msg screenshot-region";
            repeat = false;
          };
          "Shift+Print" = {
            action = "spawn noctalia msg screenshot-fullscreen";
            repeat = false;
          };

          # --- 音量 / 亮度 / 媒体键 --------------------------------------------
          # 走 Noctalia IPC 而不是文档示例里的 wpctl/brightnessctl/playerctl:
          # 本机只装了 wpctl, 而且 Noctalia 会顺带画 OSD。
          # allow_when_locked: 锁屏下仍要能调音量/亮度 (上游 keybinds 文档推荐)。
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
