# lossilk.desktop._.social._.piliplus 提供使用 Flutter GUI 的 B 站第三方客户端 PiliPlus。
#
# B 站与 qq、telegram 和 wechat 同属社交与内容平台, 因此该切面放在 social 子命名空间下, 而不是 apps。
#
# 该包来自仓库本地 pkgs/by-name/piliplus, 直接打包上游 release 提供的 .deb 文件。
# 此处没有采用 nixpkgs 的源码构建方式, 因为 nixpkgs 的 Flutter 版本低于上游要求。
# 上游从 2.1.1 起依赖的 material_ui fork 引用了新版 SDK 的内部符号, 导致无法编译。
# 完整原因和实测记录见该 derivation 顶部的注释, 这里不再重复。
#
# den 的 class module 只注入 pkgs 和 lib, 不注入 inputs, 所以在外层接收 inputs。
# 引用本地包时显式写成 inputs.self.packages.${system}.piliplus, 而不是 pkgs.piliplus,
# 以便明确区分本地包与 nixpkgs 包。
#
# 本切面只安装软件包, 不管理配置文件。
# PiliPlus 的登录态、播放设置和缓存属于应用运行期写入的状态, 与 obsidian 的 settings 相同, 不由 Nix 生成。
{inputs, ...}: {
  lossilk.desktop._.social._.piliplus.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.piliplus
    ];
  };
}
