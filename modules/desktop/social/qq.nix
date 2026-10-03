# lossilk.desktop._.social._.qq —— 腾讯 QQ (Linux 原生 NT 客户端) + Wayland 修复。
#
# 两件事:
#
# 1. QQ 本体。nixpkgs 的 `qq` 是 Electron 打包, wrapper 只在 `NIXOS_OZONE_WL` 非空时
#    追加 `--ozone-platform=wayland --enable-features=WaylandWindowDecorations
#    --enable-wayland-ime=true --wayland-text-input-version=3`
#    (见 pkgs/by-name/qq/qq/package.nix 的 makeShellWrapper 调用)。
#    本机是 Wayland-only (Umbriel)。fcitx5 的 Wayland frontend 依赖 text-input-v3
#    才能进 Electron 正文, 所以这里用包自带的 `commandLineArgs` 显式补同样一组标志,
#    而不是全局开 NIXOS_OZONE_WL —— 后者会把所有 Chromium/Electron 程序一起切到
#    Wayland 并改变它们的输入法路径。
#
# 2. Wayland 修复走上游 flake 的 NixOS 模块 (`inputs.linuxqq-wayland-fix` 的
#    `programs.linuxqq-wayland-fix`)。它的启动器 `QQ（Wayland修复版）` 用 LD_PRELOAD
#    注入四个库, 修屏幕共享 (portal + PipeWire)、X11↔Wayland 剪贴板桥、截图闪退、
#    共享边框/通知条。
#
#    为什么不再本地打包: 这份包曾经构建不过 —— postFixup 用 `--replace-fail` 硬匹配
#    launcher 源码, 而上游自己改过那些行 (v0.2.13 就带着坏包发出去了)。v0.2.14 补齐了
#    失配的那条补丁, 并把 libXRes 依赖写成 store 绝对路径 (#21 / #24 / #27), 所以本地
#    fork 已删除。flake.lock pin 住 rev; 上游再漂移时构建会**直接失败** (--replace-fail),
#    不会静默产出坏包 —— 升级时如果包构建不过, 先去看它的 postFixup 是否还匹配 launcher。
#
# 接线要点: 模块默认装的是**裸 pkgs.qq**, 那会丢掉 wayland-ime 那组标志 (fcitx5 在 QQ
# 里就打不出中文)。所以显式传 `qq`, 即下面这份 override —— 它同时是启动器的 exec 目标
# (模块把它写进 `QQ_WAYLAND_FIX_QQ`) 和菜单图标的来源。
#
# 菜单里只留「QQ（Wayland修复版）」。QQ 本体仍然要装 —— 它同时是启动器的 exec 目标
# 和 `Icon=qq` 的图标来源 (菜单图标解析要 `$out/share/icons` 被 union 进
# `$XDG_DATA_DIRS/icons`) —— 但它的原始 `QQ` 条目不带任何修复 (没有剪贴板桥、
# 没有屏幕共享、按截图键闪退), 所以那个 desktop 文件在构建期直接删掉。
#
# 依赖 (不在本文件管): 屏幕共享走 xdg-desktop-portal 的 ScreenCast, 后端由
# `desktop._.platform._.portal` + Umbriel 的 `programs.umbriel` 接线提供;
# 剪贴板桥需要合成器的 data-control 协议 (Umbriel 有 wlr-data-control);
# 截图走 wlr-screencopy (Umbriel 已实现), KDE/GNOME 才走各自的 helper/portal 分支。
#
# 自检: `linuxqq-wayland-fix --doctor`。
{inputs, ...}: {
  lossilk.desktop._.social._.qq.nixos = {pkgs, ...}: let
    qq =
      (pkgs.qq.override {
        commandLineArgs = "--ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true --wayland-text-input-version=3";
      })
      .overrideAttrs (old: {
        # 去掉原始菜单条目 (见文件头)。删文件而不是 NoDisplay: 要的是彻底看不到它。
        # 图标不受影响 —— QQ 仍在 systemPackages 里, `share/icons` 照旧被 union,
        # 抛掉的只有那个 .desktop。
        #
        # 两条断言让构建自己证明删除完成 —— QQ 换了 .desktop 布局时直接失败,
        # 而不是静默留一个可见的、不带修复的入口 (或不声不响什么都没删掉)。
        postInstall =
          (old.postInstall or "")
          + ''
            desktop=$out/share/applications/qq.desktop
            test -e "$desktop" || {
              echo "qq.desktop: 不存在, 上游布局变了" >&2
              exit 1
            }
            rm -f "$desktop"
            test ! -e "$desktop" || {
              echo "qq.desktop: 没删掉" >&2
              exit 1
            }
          '';
      });
  in {
    imports = [inputs.linuxqq-wayland-fix.nixosModules.default];

    programs.linuxqq-wayland-fix = {
      enable = true;
      inherit qq;
    };
  };
}
