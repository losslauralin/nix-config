# QQ (Linux 原生 NT 客户端): 本仓库的 override + 上游 Wayland 修复包。
#
# 本体。nixpkgs 的 wrapper 只在 `NIXOS_OZONE_WL` 与 `WAYLAND_DISPLAY` 都非空时才追加
# `--ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true
# --wayland-text-input-version=3` (pkgs/by-name/qq/qq 的 makeShellWrapper; `commandLineArgs` 默认空串)。
# `NIXOS_OZONE_WL` 全局开会把所有 Chromium/Electron 程序一起切到 Wayland 并改掉它们的输入法
# 路径, 所以这组标志由每个包自己的 `commandLineArgs` 显式补。fcitx5 的 Wayland frontend
# 依赖 text-input-v3 才能进 Electron 正文。
#
# 修复包走上游 flake 的 NixOS 模块 (`inputs.linuxqq-wayland-fix` 的 `programs.linuxqq-wayland-fix`),
# 启动器用 LD_PRELOAD 注入四个库: 屏幕共享 (portal + PipeWire)、剪贴板 (v0.2.19 起 QQ 直接读写
# Wayland 剪贴板, 不再桥接 X11)、截图、共享边框/通知条。
#
# 为什么不再本地打包: 上游 postFixup 用 `--replace-fail` 硬匹配 launcher 源码, 它一漂移构建就
# **直接失败**, 不会静默产出坏包。升级后必须真构建; 炸了先看 postFixup 是否还匹配 launcher。
#
# 显式传下面的 `qq`: 模块的 `qq` 选项默认是裸的 (allowUnfree 下的) `pkgs.qq`, 而带上面那组标志
# 的是这份 override。它同时被 bake 进启动器的 `QQ_WAYLAND_FIX_QQ` 并装进 systemPackages ——
# 原生 QQ 的菜单项和 `Icon=qq` 的图标都来自它, 所以包要留, 只删它那条 `.desktop`。
#
# 依赖 (不在本文件管): 屏幕共享走 portal 的 ScreenCast (缺 portal 时模块自己会 warning), 后端由
# `desktop._.platform._.portal` + Umbriel 的 `programs.umbriel` 接线提供; 截图走 wlr-screencopy。
# 自检: `linuxqq-wayland-fix --doctor`。
{inputs, ...}: {
  # Linux QQ 的 Wayland 修复 (屏幕共享 / 剪贴板 / 截图闪退)。只取它的 NixOS 模块:
  # 模块用宿主 pkgs 构建它自带的 nix/package.nix, 并把 QQ 的启动脚本路径 bake 进启动器。
  # 之前这份包构建不过 (postFixup 的 sed 与上游 launcher 不同步), 所以本地 fork 了一份;
  # v0.2.14 补上了那条补丁, fork 不再需要。
  # follow nixpkgs: 它自己也声明了同一个 nixpkgs input, 不 follow 会引入第二份。
  flake-file.inputs.linuxqq-wayland-fix = {
    url = "github:SHORiN-KiWATA/linuxqq-wayland-fix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.desktop._.social._.qq.nixos = {pkgs, ...}: let
    qq =
      (pkgs.qq.override {
        commandLineArgs = "--ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true --wayland-text-input-version=3";
      })
      .overrideAttrs (old: {
        # 删文件而不是 NoDisplay: 菜单里要彻底看不到它。两条断言让上游换 .desktop 布局时构建
        # 直接失败, 而不是静默留下一个不带修复的入口。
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
