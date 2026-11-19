# lossilk.desktop._.apps._.pulse —— Pulse: 系统活动监视器 (MyGo / WebKitGTK GUI)。
#
# 包本身是仓库本地 by-name 包 (pkgs/by-name/pulse), 从上游 release 的 .tar.gz
# 重打包 —— 上游源码私有, 只发二进制。自更新由 "包管理器安装" 这个事实接管,
# 证据写在那个 derivation 的开头; 这里只做布线。
#
# `inputs` 取在外层: den 的 class module (homeManager) 只注入 pkgs/lib 等, 不注入
# inputs —— 写进 class module 的函数签名会在求值时炸。消费本地包的既定形态是显式取
# `inputs.self.packages.${system}.pulse`, 而不是 `pkgs.pulse`:
# 后者会把 "这是本地包还是 nixpkgs 包" 藏起来。
#
# 只装包, 不写配置: Pulse 的状态 (窗口设置、跳过哪个版本) 由应用自己在 XDG 目录里
# 维护, 不是 Nix 该生成的文件 —— 同 obsidian.nix 里「settings 交给应用自己维护」的理由。
{inputs, ...}: {
  lossilk.desktop._.apps._.pulse.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.pulse
    ];
  };
}
