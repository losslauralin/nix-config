# Pulse 是基于 MyGo 和 WebKitGTK 构建的系统活动监视器图形应用。
#
# 该包位于仓库本地的 pkgs/by-name/pulse，通过重新打包上游发布的 .tar.gz 构建。
# 上游源码不公开，仅发布二进制产物。
# 应用自更新由包管理器安装方式替代，具体依据记录在该 derivation 文件开头。本文件只负责接入该包。
#
# 外层函数负责接收 inputs。den 的 homeManager class module 只注入 pkgs 和 lib 等参数，不注入 inputs，
# 将其写入 class module 函数签名会在求值时报错。
# 本仓库引用本地包时显式使用 `inputs.self.packages.${system}.pulse`，不使用 `pkgs.pulse`。
# 使用 `pkgs.pulse` 会隐藏该包来自本地仓库还是 nixpkgs。
#
# 本模块只安装包，不生成配置文件。
# Pulse 将窗口设置和跳过的版本等状态保存在 XDG 目录中并自行维护，不由 Nix 生成，
# 这与 obsidian.nix 的配置策略一致。
{inputs, ...}: {
  lossilk.desktop._.apps._.pulse.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.pulse
    ];
  };
}
