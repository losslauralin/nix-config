# Omamail 是用 Rust + NSH（GTK4）编写的桌面邮件客户端，取代原先 gui.nix 里的 thunderbird。
# 包位于仓库本地的 pkgs/by-name/omamail，重打包上游发布的 Linux .tar.gz；
# 归档结构、可执行文件必须与 nsh/ 同目录的原因以及自更新为何在 Nix store 上失败，都记录在该 derivation 头部。
#
# 与 pulse.nix、obsidian.nix 一致，消费本地包时显式写 `pkgs.local.omamail`，以区分本地包与 nixpkgs 包。
#
# 本切面只安装包，不生成配置文件：账号、OAuth token、本地缓存和窗口状态都由应用写入
# $XDG_DATA_HOME/dev.huacnlee.omamail，属于运行期状态，不能由 Nix 覆盖。
#
# 不设置 xdg.mimeApps.defaultApplications 声明 mailto: 默认处理程序，原因:
#   - `~/.config/mimeapps.list` 是运行时状态文件，Chrome、Telegram 等应用会重写它；
#     由 Home Manager 接管该文件会在 activation 阶段报 "Existing file would be clobbered"，
#     与 file-manager.nix、mygo-music.nix 记录的情况相同。
#   - Omamail 自己在设置页提供「设为默认邮件客户端」的开关（omamail-native 的 MailClient.setDefault），
#     它除了 xdg-mime 还会写自己的隐藏入口 dev.huacnlee.omamail.mailto.desktop，
#     并顺带改写 Omarchy 的 Hyprland 快捷键块，比这里静态写一条关联更完整。
#   - 该开关要靠 update-desktop-database 刷新 MIME 缓存，NixOS 上没有它时只会打日志，不影响默认项写入。
{
  lossilk.desktop._.apps._.omamail.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.local.omamail
    ];
  };
}
