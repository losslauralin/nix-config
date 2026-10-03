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
# 2. Wayland 修复包 (本地 fork, 见 pkgs/by-name/linuxqq-wayland-fix/package.nix)。
#    它的启动器 `QQ（Wayland修复版）` 用 LD_PRELOAD 注入四个库, 修屏幕共享 (portal +
#    PipeWire)、X11↔Wayland 剪贴板桥、截图闪退、共享边框/通知条。
#
# 接线要点: 修复包在构建期把 `QQ_WAYLAND_FIX_QQ` bake 成 `qqPackage` 的启动脚本路径,
# 所以必须把**上面那份 override 后的 qq** 传给它 —— 用默认的裸 pkgs.qq 会丢掉
# wayland-ime 那组标志, fcitx5 在 QQ 里就打不出中文。
#
# 装到系统层 (`environment.systemPackages`): 菜单项、LD_PRELOAD 与
# `QQ_WAYLAND_FIX_QQ` 都是 store 绝对路径, 不依赖用户 profile; 上游修复包本身也是
# 按系统层设计的 (它的 NixOS 模块就这么装)。QQ 本体一起装在这里, 免得系统装启动器、
# 用户 profile 装被它 exec 的 QQ 这种跨层耦合。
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

    linuxqq-wayland-fix =
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.linuxqq-wayland-fix
      .override {qqPackage = qq;};
  in {
    environment.systemPackages = [
      qq
      linuxqq-wayland-fix
    ];
  };
}
